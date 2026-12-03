import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubit/onboarding_cubit.dart';
import '../../cubit/onboarding_state.dart';
import '../widgets/labeled_field.dart';
import '../widgets/step_scaffold.dart';
import 'selection_screens.dart';

/// Page 5: optional four-digit lock screen PIN. Applying happens when leaving
/// this page, so it also shows the progress and any helper error.
class PinScreen extends StatefulWidget {
  const PinScreen({super.key});

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  late final TextEditingController _pin;
  late final TextEditingController _confirm;
  final _pinFocus = FocusNode();
  final _confirmFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final s = context.read<OnboardingCubit>().state;
    _pin = TextEditingController(text: s.pin);
    _confirm = TextEditingController(text: s.pinConfirmation);
    // `autofocus` is not honoured by the eLinux embedder, so ask explicitly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pinFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    _pinFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _skip(OnboardingCubit cubit) {
    _pin.clear();
    _confirm.clear();
    cubit.setPin('');
    cubit.setPinConfirmation('');
    cubit.next();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    final digits = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)];
    return BlocBuilder<OnboardingCubit, OnboardingState>(
      builder: (context, state) {
        final applying = state.applyStatus == ApplyStatus.applying;
        return StepScaffold(
          title: 'Lock screen PIN',
          subtitle: 'A four-digit PIN is quicker than your password. '
              'You can skip this.',
          stepIndex: 4,
          stepCount: kStepCount,
          onBack: cubit.back,
          busy: applying,
          nextLabel: 'Finish',
          onNext: cubit.pinProblem == null ? cubit.next : null,
          error: state.applyStatus == ApplyStatus.failed
              ? state.errorMessage
              : null,
          secondary: TextButton(
            key: const Key('skip-pin'),
            onPressed: applying ? null : () => _skip(cubit),
            child: const Text('Skip'),
          ),
          child: SingleChildScrollView(
            child: Column(
              children: [
                LabeledField(
                  label: 'PIN',
                  controller: _pin,
                  focusNode: _pinFocus,
                  obscure: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  onChanged: cubit.setPin,
                  onSubmitted: (_) => _confirmFocus.requestFocus(),
                ),
                LabeledField(
                  label: 'Confirm PIN',
                  controller: _confirm,
                  focusNode: _confirmFocus,
                  obscure: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  textInputAction: TextInputAction.done,
                  onChanged: cubit.setPinConfirmation,
                  onSubmitted: (_) {
                    if (cubit.pinProblem == null) cubit.next();
                  },
                  error: state.pinConfirmation.isNotEmpty
                      ? cubit.pinProblem
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
