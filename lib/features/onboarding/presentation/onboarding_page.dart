import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/onboarding_cubit.dart';
import '../cubit/onboarding_state.dart';
import 'screens/account_screen.dart';
import 'screens/finish_screen.dart';
import 'screens/pin_screen.dart';
import 'screens/selection_screens.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  // Keeps keyboard shortcuts working even when no field has focus.
  final FocusNode _root = FocusNode(debugLabel: 'onboarding-root');

  @override
  void initState() {
    super.initState();
    _claimFocusIfLost();
  }

  /// After a page change the focused field is gone and focus is lost; take it
  /// back so the shortcuts keep working. A field that wants focus asks for it
  /// itself, and then `_root.hasFocus` is true (a descendant has it).
  void _claimFocusIfLost() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_root.hasFocus) _root.requestFocus();
    });
  }

  @override
  void dispose() {
    _root.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    // Hardware-keyboard shortcuts (QEMU, desktop): the device itself is touch.
    // CallbackShortcuts must be an ancestor of the focused node: key events
    // bubble up from the focus, they are not delivered to its descendants.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            cubit.next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
            cubit.back,
      },
      child: Focus(
        focusNode: _root,
        child: BlocListener<OnboardingCubit, OnboardingState>(
          listenWhen: (a, b) =>
              a.step != b.step || a.loadStatus != b.loadStatus,
          listener: (_, _) => _claimFocusIfLost(),
          child: _scaffold(),
        ),
      ),
    );
  }

  Widget _scaffold() {
    return Scaffold(
      body: BlocBuilder<OnboardingCubit, OnboardingState>(
        buildWhen: (a, b) =>
            a.step != b.step ||
            a.loadStatus != b.loadStatus ||
            a.errorMessage != b.errorMessage && b.loadStatus == LoadStatus.failed,
        builder: (context, state) {
          switch (state.loadStatus) {
            case LoadStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case LoadStatus.failed:
              return _LoadFailed(
                message: state.errorMessage ?? 'Something went wrong',
                onRetry: context.read<OnboardingCubit>().load,
              );
            case LoadStatus.ready:
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: KeyedSubtree(
                  key: ValueKey(state.step),
                  child: switch (state.step) {
                    OnboardingStep.welcome => const WelcomeScreen(),
                    OnboardingStep.keyboard => const KeyboardScreen(),
                    OnboardingStep.timezone => const TimezoneScreen(),
                    OnboardingStep.account => const AccountScreen(),
                    OnboardingStep.pin => const PinScreen(),
                    OnboardingStep.finish => const FinishScreen(),
                  },
                ),
              );
          }
        },
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
