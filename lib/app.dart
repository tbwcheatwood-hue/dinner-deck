import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme.dart';
import 'features/shell/app_shell.dart';
import 'state/app_controller.dart';
import 'state/app_scope.dart';
import 'ui/widgets.dart';

class DinnerDeckApp extends StatelessWidget {
  const DinnerDeckApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final mode = switch (controller.settings.themeMode) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          };
          return MaterialApp(
            title: 'Dinner Deck',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: controller.loading
                ? const _BootScreen()
                : controller.startupError != null
                ? _StartupErrorScreen(
                    message: controller.startupError!,
                    onRetry: controller.initialize,
                  )
                : const AppShell(),
            builder: (context, child) {
              final platformBrightness =
                  MediaQuery.maybeOf(context)?.platformBrightness ??
                  Brightness.light;
              final isDark =
                  mode == ThemeMode.dark ||
                  (mode == ThemeMode.system &&
                      platformBrightness == Brightness.dark);
              SystemChrome.setSystemUIOverlayStyle(
                SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                  statusBarBrightness: isDark
                      ? Brightness.dark
                      : Brightness.light,
                  systemNavigationBarColor: isDark
                      ? AppColors.darkSurface
                      : Colors.white,
                  systemNavigationBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                ),
              );
              return child ?? const SizedBox.shrink();
            },
          );
        },
      ),
    );
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cobalt,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.cream,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.dinner_dining_rounded,
                color: AppColors.cobalt,
                size: 38,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'DINNER DECK',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppColors.cream,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 18),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.orange,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageBody(
        child: Center(
          child: EmptyState(
            icon: Icons.storage_rounded,
            title: 'Could not open your local plan',
            message:
                'Your data stays on this device. Dinner Deck could not open its database.\n\n$message',
            action: FilledButton(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ),
        ),
      ),
    );
  }
}
