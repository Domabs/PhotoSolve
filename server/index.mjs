import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';
import { mkdir, readFile, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import mysql from 'mysql2/promise';

const here = path.dirname(fileURLToPath(import.meta.url));
const uploadDirectory = path.join(here, 'uploads');
const host = process.env.HOST ?? '127.0.0.1';
const port = Number(process.env.PORT ?? 8787);
const dbHost = process.env.DB_HOST ?? '127.0.0.1';
const dbSocketPath = process.env.DB_SOCKET_PATH?.trim();
const isLocalDbHost = ['localhost', '127.0.0.1', '::1'].includes(dbHost);
const apiKey = process.env.OPENAI_API_KEY;
const model = process.env.OPENAI_MODEL;
const maxBodyBytes = 11 * 1024 * 1024;
const maxImageBytes = 7 * 1024 * 1024;
const supportedImageTypes = new Set([
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/gif',
]);
const imageExtensions = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
};

const pool = mysql.createPool({
  ...(dbSocketPath
    ? { socketPath: dbSocketPath }
    : { host: dbHost, port: Number(process.env.DB_PORT ?? 3306) }),
  // 로컬 개발 DB만 TLS 없는 루프백 연결에서 인증 키 교환을 허용
  ...(!dbSocketPath && isLocalDbHost ? { allowPublicKeyRetrieval: true } : {}),
  user: process.env.DB_USER ?? 'root',
  password: process.env.DB_PASSWORD ?? '',
  database: process.env.DB_NAME ?? 'photosolve',
  waitForConnections: true,
  connectionLimit: 5,
  queueLimit: 0,
  charset: 'utf8mb4',
  supportBigNumbers: true,
  bigNumberStrings: true,
});

let questionKeywordsReady;
// 기존 DB에 문제 검색 키워드 컬럼이 없으면 추가
// 기존 DB에는 키워드 컬럼 없어서 추가 한 함수임
async function ensureQuestionKeywordsColumn() {
  if (!questionKeywordsReady) {
    questionKeywordsReady = (async () => {
      const [columns] = await pool.execute(
        `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'questions' AND COLUMN_NAME = 'keywords'`,
      );
      if (!columns.length) await pool.query("ALTER TABLE questions ADD COLUMN keywords VARCHAR(500) NOT NULL DEFAULT '' AFTER mime_type");
    })().catch((error) => { questionKeywordsReady = undefined; throw error; });
  }
  return questionKeywordsReady;
}

let categoryOrderReady;
// 기존 DB에 카테고리 정렬 순서 컬럼이 없으면 추가하고 초기 순서 채움
async function ensureCategoryOrderColumn() {
  if (!categoryOrderReady) {
    categoryOrderReady = (async () => {
      const [columns] = await pool.execute(
        `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categories' AND COLUMN_NAME = 'sort_order'`,
      );
      if (!columns.length) {
        await pool.query('ALTER TABLE categories ADD COLUMN sort_order INT NOT NULL DEFAULT 0 AFTER name');
        const [existing] = await pool.query(
          'SELECT id FROM categories ORDER BY is_default DESC, name ASC',
        );
        for (let order = 0; order < existing.length; order += 1) {
          await pool.execute('UPDATE categories SET sort_order = ? WHERE id = ?', [order, existing[order].id]);
        }
      }
    })().catch((error) => { categoryOrderReady = undefined; throw error; });
  }
  return categoryOrderReady;
}

// 카테고리를 저장된 순서대로 조회
async function listCategories() {
  const [categories] = await pool.query(
    'SELECT id, name, is_default AS isDefault, created_at AS createdAt FROM categories ORDER BY sort_order ASC, id ASC',
  );
  return categories;
}

// 상태 코드와 JSON 데이터를 HTTP 응답으로 보냄
function sendJson(response, status, payload) {
  response.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  });
  response.end(JSON.stringify(payload));
}

// 요청 본문 크기를 제한하면서 JSON으로 읽음
async function readJson(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > maxBodyBytes) {
      const error = new Error('요청 크기가 너무 커요.');
      error.status = 413;
      throw error;
    }
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    const error = new Error('요청 형식이 올바르지 않아요.');
    error.status = 400;
    throw error;
  }
}

// Base64 이미지의 형식과 용량을 확인한 뒤 바이트 데이터로 변환함
function parseImage(body) {
  const image = typeof body?.image === 'string' ? body.image : '';
  const mimeType = typeof body?.mimeType === 'string'
    ? body.mimeType.toLowerCase()
    : '';
  if (
    !image ||
    image.length > Math.ceil(maxImageBytes * 4 / 3) + 8 ||
    !/^[A-Za-z0-9+/]+={0,2}$/.test(image) ||
    !supportedImageTypes.has(mimeType)
  ) {
    const error = new Error('JPG, PNG, WEBP 또는 GIF 사진을 사용해 주세요.');
    error.status = 400;
    throw error;
  }
  const bytes = Buffer.from(image, 'base64');
  if (!bytes.length || bytes.length > maxImageBytes) {
    const error = new Error('사진 용량은 7MB 이하여야 해요.');
    error.status = 400;
    throw error;
  }
  return { bytes, mimeType };
}

// 문제+카테고리+풀이 조인 조회
async function readQuestion(id, executor = pool) {
  const [rows] = await executor.execute(
    `SELECT q.id, q.category_id AS categoryId, c.name AS categoryName,
            q.image_path AS imagePath, q.mime_type AS mimeType,
            q.keywords AS keywords, s.explanation, q.created_at AS createdAt, q.updated_at AS updatedAt
       FROM questions q
       LEFT JOIN categories c ON c.id = q.category_id
       LEFT JOIN solutions s ON s.question_id = q.id
      WHERE q.id = ?`,
    [id],
  );
  return rows[0] ?? null;
}

// ID로 카테고리 한 건을 조회
async function readCategory(id) {
  const [rows] = await pool.execute(
    'SELECT id, name, is_default AS isDefault, created_at AS createdAt FROM categories WHERE id = ?',
    [id],
  );
  return rows[0] ?? null;
}

// 이미지를 OpenAI 비전 API에 보내고 풀이 텍스트를 반환
async function askModel(image, mimeType, prompt = '') {
  if (!apiKey || !model) {
    const error = new Error('서버에 OPENAI_API_KEY와 OPENAI_MODEL을 설정해 주세요.');
    error.status = 503;
    throw error;
  }
  let upstream;
  try {
    upstream = await fetch('https://api.openai.com/v1/responses', {
      method: 'POST',
      headers: {
        authorization: `Bearer ${apiKey}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        model,
        instructions: '사진 속 문제를 정확히 풀이해. 사용자의 추가 요청이 있으면 풀이 방식과 설명 수준에 반영해. 사진에서 읽을 수 없는 내용은 추측하지 말고 밝혀 줘. 별도 요청이 없으면 한국어로 자연스럽게 답하고, 인사나 불필요한 안내, 마크다운 강조 기호는 넣지 마. 수식은 인라인은 \\(...\\), 별도 줄 수식은 \\[...\\] 형식으로 감싸. 이미 풀려 있는 문제라면 정답을 확인하고 틀린 부분과 이유를 설명해.',

        input: [{
          role: 'user',
          content: [
            { type: 'input_text', text: '사진에서 확인되는 내용만 바탕으로 자연스럽게 풀이해 줘.' },
            ...(prompt ? [{ type: 'input_text', text: `사용자의 추가 풀이 요청: ${prompt}` }] : []),
            {
              type: 'input_image',
              image_url: `data:${mimeType};base64,${image.toString('base64')}`,
              detail: 'high',
            },
          ],
        }],
        max_output_tokens: 1600,
      }),
      signal: AbortSignal.timeout(60_000),
    });
  } catch (cause) {
    console.error(
      'OpenAI connection failed:',
      cause?.name ?? 'Error',
      cause?.cause?.code ?? cause?.message ?? 'Unknown connection error',
    );
    const error = new Error('AI 서버에 연결하지 못했어요. 인터넷 연결을 확인한 뒤 다시 시도해 주세요.');
    error.status = 502;
    throw error;
  }
  const data = await upstream.json().catch(() => ({}));
  if (!upstream.ok) {
    const detail = data?.error?.message;
    console.error('OpenAI request failed:', upstream.status, data?.error?.code ?? '', detail ?? 'No error detail');
    const error = new Error(
      typeof detail === 'string' && detail
        ? `AI 풀이 요청 실패: ${detail}`
        : 'AI 풀이 요청에 실패했어요. 모델과 API 사용량 설정을 확인해 주세요.',
    );
    error.status = 502;
    throw error;
  }
  const outputItems = Array.isArray(data.output) ? data.output : [];
  const solution = outputItems
    .filter((item) => item?.type === 'message')
    .flatMap((item) => Array.isArray(item.content) ? item.content : [])
    .filter((item) => item?.type === 'output_text')
    .map((item) => typeof item.text === 'string' ? item.text : '')
    .join('\n')
    .trim();
  if (!solution) {
    const error = new Error('AI가 풀이 내용을 반환하지 않았어요.');
    error.status = 502;
    throw error;
  }
  return solution;
}

// [이미지 파일 + 문제 + 풀이]함께 저장
async function saveQuestion({ imageBytes, mimeType, explanation, keywords, categoryId }) {
  const filename = `${randomUUID()}.${imageExtensions[mimeType]}`;
  const relativeImagePath = `/uploads/${filename}`;
  const absoluteImagePath = path.join(uploadDirectory, filename);
  let connection;
  let committed = false;
  try {
    await mkdir(uploadDirectory, { recursive: true });
    await writeFile(absoluteImagePath, imageBytes, { flag: 'wx' });
    connection = await pool.getConnection();
    await connection.beginTransaction();
    if (categoryId !== null) {
      const [categories] = await connection.execute(
        'SELECT id FROM categories WHERE id = ?',
        [categoryId],
      );
      if (!categories.length) {
        const error = new Error('선택한 카테고리가 없어요.');
        error.status = 400;
        throw error;
      }
    }
    const [created] = await connection.execute(
      'INSERT INTO questions (category_id, image_path, mime_type, keywords) VALUES (?, ?, ?, ?)',
      [categoryId, relativeImagePath, mimeType, keywords],
    );
    await connection.execute(
      'INSERT INTO solutions (question_id, explanation) VALUES (?, ?)',
      [created.insertId, explanation],
    );
    const question = await readQuestion(created.insertId, connection);
    await connection.commit();
    committed = true;
    return question;
  } catch (error) {
    if (connection) await connection.rollback().catch(() => {});
    if (!committed) await unlink(absoluteImagePath).catch(() => {});
    throw error;
  } finally {
    connection?.release();
  }
}

// Health, 이미지, 카테고리, 문제, 풀이 API 요청을 경로와 HTTP 메서드별로 처리
async function handleRequest(request, response) {
  const url = new URL(request.url, `http://${request.headers.host ?? 'localhost'}`);
  const pathname = url.pathname;

  // 서버, DB 연결 상태와 API 설정 여부를 확인함
  if (request.method === 'GET' && pathname === '/health') {
    let dbConnected = false;
    try {
      await pool.query('SELECT 1');
      dbConnected = true;
    } catch {}
    return sendJson(response, dbConnected ? 200 : 503, {
      ok: dbConnected,
      dbConnected,
      apiConfigured: Boolean(apiKey && model),
    });
  }

  // 저장된 문제 이미지를 파일명 검사 후 반환
  if (request.method === 'GET' && pathname.startsWith('/uploads/')) {
    const filename = path.basename(pathname);
    if (!/^[0-9a-f-]+\.(jpg|png|webp|gif)$/i.test(filename)) {
      return sendJson(response, 404, { error: 'Image not found.' });
    }
    try {
      const bytes = await readFile(path.join(uploadDirectory, filename));
      const ext = path.extname(filename).slice(1).toLowerCase();
      const mime = Object.entries(imageExtensions).find(([, value]) => value === ext)?.[0];
      response.writeHead(200, {
        'content-type': mime ?? 'application/octet-stream',
        'cache-control': 'private, max-age=3600',
      });
      return response.end(bytes);
    } catch {
      return sendJson(response, 404, { error: 'Image not found.' });
    }
  }

  // 카테고리 목록을 정렬 순서대로 반환
  if (request.method === 'GET' && pathname === '/categories') {
    await ensureCategoryOrderColumn();
    const categories = await listCategories();
    return sendJson(response, 200, { categories });
  }

  // 카테고리 순서를 검증하고 트랜잭션으로 저장
  if (request.method === 'PUT' && pathname === '/categories/order') {
    await ensureCategoryOrderColumn();
    const body = await readJson(request);
    const ids = body?.ids;
    if (!Array.isArray(ids) || ids.some((id) => !Number.isInteger(id) || id < 1)) {
      return sendJson(response, 400, { error: '카테고리 순서 정보가 올바르지 않아요.' });
    }
    if (new Set(ids).size !== ids.length) {
      return sendJson(response, 400, { error: '중복된 카테고리가 있어요.' });
    }
    const connection = await pool.getConnection();
    try {
      await connection.beginTransaction();
      const [rows] = await connection.query('SELECT id FROM categories ORDER BY id FOR UPDATE');
      const currentIds = rows.map((row) => Number(row.id));
      if (ids.length !== currentIds.length || ids.some((id) => !currentIds.includes(id))) {
        await connection.rollback();
        return sendJson(response, 400, { error: '카테고리 목록이 바뀌었어요. 새로고침 후 다시 시도해 주세요.' });
      }
      for (let order = 0; order < ids.length; order += 1) {
        await connection.execute('UPDATE categories SET sort_order = ? WHERE id = ?', [order, ids[order]]);
      }
      await connection.commit();
    } catch (error) {
      await connection.rollback();
      throw error;
    } finally {
      connection.release();
    }
    return sendJson(response, 200, { categories: await listCategories() });
  }

  // 카테고리 ID 경로의 수정·삭제 요청을 처리
  const categoryMatch = pathname.match(/^\/categories\/(\d+)$/);
  if (categoryMatch && request.method === 'PATCH') {
    const id = Number(categoryMatch[1]);
    const body = await readJson(request);
    const name = typeof body?.name === 'string' ? body.name.trim() : '';
    if (!name || name.length > 80) return sendJson(response, 400, { error: '카테고리 이름은 1~80자여야 해요.' });
    try {
      const [result] = await pool.execute('UPDATE categories SET name = ? WHERE id = ?', [name, id]);
      if (!result.affectedRows) return sendJson(response, 404, { error: '카테고리를 찾을 수 없어요.' });
      return sendJson(response, 200, { category: await readCategory(id) });
    } catch (error) {
      if (error.code === 'ER_DUP_ENTRY') return sendJson(response, 409, { error: '이미 있는 카테고리 이름이에요.' });
      throw error;
    }
  }
  if (categoryMatch && request.method === 'DELETE') {
    const id = Number(categoryMatch[1]);
    const connection = await pool.getConnection();
    try {
      await connection.beginTransaction();
      const [categories] = await connection.execute(
        'SELECT id FROM categories WHERE id = ? FOR UPDATE',
        [id],
      );
      if (!categories.length) {
        await connection.rollback();
        return sendJson(response, 404, { error: '카테고리를 찾을 수 없어요.' });
      }
      // 연결된 문제를 먼저 미분류(NULL)로 바꾸고 카테고리를 삭제
      await connection.execute(
        'UPDATE questions SET category_id = NULL WHERE category_id = ?',
        [id],
      );
      await connection.execute('DELETE FROM categories WHERE id = ?', [id]);
      await connection.commit();
      return sendJson(response, 200, { deleted: true });
    } catch (error) {
      await connection.rollback();
      throw error;
    } finally {
      connection.release();
    }
  }

  // 새 카테고리 추가 (마지막에)
  if (request.method === 'POST' && pathname === '/categories') {
    await ensureCategoryOrderColumn();
    const body = await readJson(request);
    const name = typeof body?.name === 'string' ? body.name.trim() : '';
    if (!name || name.length > 80) return sendJson(response, 400, { error: '카테고리 이름은 1~80자여야 해요.' });
    try {
      const [created] = await pool.execute(
        'INSERT INTO categories (name, sort_order) SELECT ?, COALESCE(MAX(sort_order), -1) + 1 FROM categories',
        [name],
      );
      return sendJson(response, 201, { category: await readCategory(created.insertId) });
    } catch (error) {
      if (error.code === 'ER_DUP_ENTRY') return sendJson(response, 409, { error: '이미 있는 카테고리 이름이에요.' });
      throw error;
    }
  }

  // 카테고리별로 문제 목록을 조회
  if (request.method === 'GET' && pathname === '/questions') {
    await ensureQuestionKeywordsColumn();
    const rawCategoryId = url.searchParams.get('categoryId');
    if (
      rawCategoryId !== null &&
      (!/^\d+$/.test(rawCategoryId) || !Number.isSafeInteger(Number(rawCategoryId)) || Number(rawCategoryId) < 1)
    ) {
      return sendJson(response, 400, { error: '카테고리를 확인해 주세요.' });
    }
    const categoryId = rawCategoryId === null ? null : Number(rawCategoryId);
    const sql = `SELECT q.id, q.category_id AS categoryId, c.name AS categoryName,
                        q.image_path AS imagePath, q.mime_type AS mimeType,
                        q.keywords AS keywords, s.explanation, q.created_at AS createdAt, q.updated_at AS updatedAt
                   FROM questions q
                   LEFT JOIN categories c ON c.id = q.category_id
                   LEFT JOIN solutions s ON s.question_id = q.id`;
    const [questions] = categoryId !== null
      ? await pool.execute(`${sql} WHERE q.category_id = ? ORDER BY q.created_at DESC LIMIT 500`, [categoryId])
      : await pool.query(`${sql} ORDER BY q.created_at DESC LIMIT 500`);
    return sendJson(response, 200, { questions });
  }

  // 이미지를 API로 전달하고 AI 풀이 반환
  if (request.method === 'POST' && pathname === '/solve') {
    const body = await readJson(request);
    const { bytes, mimeType } = parseImage(body);
    if (body?.prompt !== undefined && typeof body.prompt !== 'string') {
      return sendJson(response, 400, { error: '추가 풀이 요청은 글자로 입력해 주세요.' });
    }
    const prompt = typeof body?.prompt === 'string' ? body.prompt.trim() : '';
    if (prompt.length > 1000) {
      return sendJson(response, 400, { error: '추가 풀이 요청은 1,000자 이내로 입력해 주세요.' });
    }
    const solution = await askModel(bytes, mimeType, prompt);
    return sendJson(response, 200, { solution });
  }

  // 새 문재로 저장 [사진, 풀이, 키워드, 카테고리]
  if (request.method === 'POST' && pathname === '/questions') {
    await ensureQuestionKeywordsColumn();
    const body = await readJson(request);
    const { bytes, mimeType } = parseImage(body);
    const explanation = typeof body?.explanation === 'string' ? body.explanation.trim() : '';
    const keywords = typeof body?.keywords === 'string' ? body.keywords.trim() : '';
    const categoryId = Number.isSafeInteger(body?.categoryId) && body.categoryId > 0
      ? body.categoryId
      : null;
    if (!explanation) return sendJson(response, 400, { error: '풀이 내용을 확인해 주세요.' });
    if (keywords.length > 500) return sendJson(response, 400, { error: '키워드는 500자 이내로 입력해 주세요.' });
    if (categoryId === null) return sendJson(response, 400, { error: '카테고리를 선택해 주세요.' });
    const question = await saveQuestion({ imageBytes: bytes, mimeType, explanation, keywords, categoryId });
    return sendJson(response, 201, { question });
  }

  // 문제 조회, 수정, 삭제 처리
  const questionMatch = pathname.match(/^\/questions\/(\d+)$/);
  if (questionMatch && request.method === 'GET') {
    await ensureQuestionKeywordsColumn();
    const question = await readQuestion(Number(questionMatch[1]));
    if (!question) return sendJson(response, 404, { error: '문제를 찾을 수 없어요.' });
    return sendJson(response, 200, { question });
  }
  if (questionMatch && request.method === 'PATCH') {
    await ensureQuestionKeywordsColumn();
    const id = Number(questionMatch[1]);
    const body = await readJson(request);
    const fields = [];
    const values = [];
    let explanation;

    if (Object.hasOwn(body ?? {}, 'keywords')) {
      if (typeof body.keywords !== 'string' || body.keywords.trim().length > 500) {
        return sendJson(response, 400, { error: '키워드는 500자 이내로 입력해 주세요.' });
      }
      fields.push('keywords = ?');
      values.push(body.keywords.trim());
    }
    if (Object.hasOwn(body ?? {}, 'categoryId')) {
      const categoryId = body.categoryId == null ? null : Number(body.categoryId);
      if (categoryId !== null && (!Number.isSafeInteger(categoryId) || categoryId < 1)) {
        return sendJson(response, 400, { error: '카테고리를 확인해 주세요.' });
      }
      fields.push('category_id = ?');
      values.push(categoryId);
    }
    if (Object.hasOwn(body ?? {}, 'explanation')) {
      explanation = typeof body.explanation === 'string' ? body.explanation.trim() : '';
      if (!explanation) return sendJson(response, 400, { error: '풀이 내용을 입력해 주세요.' });
    }
    if (!fields.length && explanation === undefined) {
      return sendJson(response, 400, { error: '수정할 내용을 입력해 주세요.' });
    }

    const connection = await pool.getConnection();
    try {
      await connection.beginTransaction();
      const existing = await readQuestion(id, connection);
      if (!existing) {
        await connection.rollback();
        return sendJson(response, 404, { error: '문제를 찾을 수 없어요.' });
      }
      if (values.some((value, index) => fields[index] === 'category_id = ?' && value !== null)) {
        const categoryId = values[fields.indexOf('category_id = ?')];
        const [categories] = await connection.execute('SELECT id FROM categories WHERE id = ?', [categoryId]);
        if (!categories.length) {
          await connection.rollback();
          return sendJson(response, 400, { error: '선택한 카테고리가 없어요.' });
        }
      }
      if (fields.length) {
        await connection.execute(`UPDATE questions SET ${fields.join(', ')} WHERE id = ?`, [...values, id]);
      }
      if (explanation !== undefined) {
        await connection.execute(
          'INSERT INTO solutions (question_id, explanation) VALUES (?, ?) ON DUPLICATE KEY UPDATE explanation = VALUES(explanation)',
          [id, explanation],
        );
      }
      const question = await readQuestion(id, connection);
      await connection.commit();
      return sendJson(response, 200, { question });
    } catch (error) {
      await connection.rollback().catch(() => {});
      throw error;
    } finally {
      connection.release();
    }
  }
  if (questionMatch && request.method === 'DELETE') {
    await ensureQuestionKeywordsColumn();
    const id = Number(questionMatch[1]);
    const existing = await readQuestion(id);
    if (!existing) return sendJson(response, 404, { error: '문제를 찾을 수 없어요.' });
    await pool.execute('DELETE FROM questions WHERE id = ?', [id]);
    await unlink(path.join(uploadDirectory, path.basename(existing.imagePath))).catch(() => {});
    return sendJson(response, 200, { deleted: true });
  }

  return sendJson(response, 404, { error: 'Not found.' });
}

// 오류처리
const server = createServer((request, response) => {
  void handleRequest(request, response).catch((error) => {
    console.error(
      'Request failed:',
      error.name ?? 'Error',
      error.code ?? '',
      error.message ?? 'No error message',
    );
    if (!response.headersSent) {
      sendJson(response, error.status ?? 500, {
        error: error.status ? error.message : '요청을 처리하지 못했어요. 서버 설정을 확인해 주세요.',
      });
    } else {
      response.destroy();
    }
  });
});

server.listen(port, host, () => {
  console.log(`PhotoSolve local API listening at http://${host}:${port}`);
});
