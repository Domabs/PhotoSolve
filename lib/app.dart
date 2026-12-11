import 'package:flutter/material.dart';

import 'screens/main_navigation_screen.dart';
import 'theme/app_colors.dart';

class PhotoSolveApp extends StatelessWidget {
  const PhotoSolveApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PhotoSolve',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.green),
      fontFamily: 'AppleSDGothicNeo',
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    ),
    home: const MainNavigationScreen(),
  );
}
