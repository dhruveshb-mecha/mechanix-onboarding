import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/backend/setup_backend.dart';
import 'core/backend/system_settings.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/cubit/onboarding_cubit.dart';
import 'features/onboarding/presentation/onboarding_page.dart';

/// Environment:
///  - `MECHANIX_ONBOARDING_FAKE=1`: use an in-memory backend (design/testing).
///  - `MECHANIX_ONBOARDING_SOCKET`: helper socket path override.
SetupBackend _backendFromEnvironment() {
  final env = Platform.environment;
  if (env['MECHANIX_ONBOARDING_FAKE'] == '1') return FakeSetupBackend();
  final socket = env['MECHANIX_ONBOARDING_SOCKET'];
  return socket == null ? SocketSetupBackend() : SocketSetupBackend(path: socket);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final fake = Platform.environment['MECHANIX_ONBOARDING_FAKE'] == '1';
  runApp(
    OnboardingApp(
      backend: _backendFromEnvironment(),
      settings: fake ? null : SystemdSettings(),
    ),
  );
}

class OnboardingApp extends StatelessWidget {
  const OnboardingApp({super.key, required this.backend, this.settings});

  final SetupBackend backend;
  final SystemSettings? settings;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => OnboardingCubit(backend, settings: settings)..load(),
      child: MaterialApp(
        title: 'Mechanix Setup',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const OnboardingPage(),
      ),
    );
  }
}
