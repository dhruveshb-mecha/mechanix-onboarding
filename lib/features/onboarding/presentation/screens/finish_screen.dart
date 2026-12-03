import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubit/onboarding_cubit.dart';
import '../../cubit/onboarding_state.dart';
import '../widgets/step_scaffold.dart';
import 'selection_screens.dart';

/// Last page: the account exists; tapping the button completes setup, and the
/// device restarts into the new account.
class FinishScreen extends StatefulWidget {
  const FinishScreen({super.key});

  @override
  State<FinishScreen> createState() => _FinishScreenState();
}

class _FinishScreenState extends State<FinishScreen> {
  bool _restarting = false;

  Future<void> _start(OnboardingCubit cubit) async {
    setState(() => _restarting = true);
    await cubit.finish();
    // On success the system reboots; if it didn't, let the user try again.
    if (mounted && cubit.state.applyStatus == ApplyStatus.failed) {
      setState(() => _restarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    final state = context.watch<OnboardingCubit>().state;
    final theme = Theme.of(context);
    final first = state.fullName.trim().split(RegExp(r'\s+')).first;
    return StepScaffold(
      title: first.isEmpty ? 'All set' : 'All set, $first',
      subtitle: _restarting
          ? 'Restarting…'
          : 'Your account is ready. The device will restart once to finish.',
      stepIndex: kStepCount - 1,
      stepCount: kStepCount,
      nextLabel: 'Start',
      busy: _restarting,
      onNext: () => _start(cubit),
      error: state.applyStatus == ApplyStatus.failed
          ? state.errorMessage
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SummaryRow('Account', '${state.fullName.trim()} (${state.username})'),
          _SummaryRow('Language', state.locale),
          _SummaryRow('Keyboard', state.keymap),
          _SummaryRow('Time zone', state.timezone),
          _SummaryRow(
            'Lock screen',
            state.pin.isEmpty ? 'Password' : 'PIN',
          ),
          const Spacer(),
          Text(
            'Sign in later with the password you just chose.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );
  }
}
