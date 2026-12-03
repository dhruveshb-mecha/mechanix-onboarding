import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubit/onboarding_cubit.dart';
import '../widgets/option_list.dart';
import '../widgets/step_scaffold.dart';

const int kStepCount = 5;

/// Page 1: language (the system locale).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    final state = context.watch<OnboardingCubit>().state;
    final lists = state.lists!;
    return StepScaffold(
      title: 'Welcome',
      subtitle: 'Choose your language',
      stepIndex: 0,
      stepCount: kStepCount,
      onNext: cubit.next,
      child: OptionList(
        items: [for (final o in lists.locales) OptionItem(o.id, o.label)],
        selectedId: state.locale,
        onSelected: cubit.selectLocale,
      ),
    );
  }
}

/// Page 2: keyboard layout.
class KeyboardScreen extends StatelessWidget {
  const KeyboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    final state = context.watch<OnboardingCubit>().state;
    final lists = state.lists!;
    return StepScaffold(
      title: 'Keyboard',
      subtitle: 'Choose your keyboard layout',
      stepIndex: 1,
      stepCount: kStepCount,
      onBack: cubit.back,
      onNext: cubit.next,
      child: OptionList(
        items: [for (final o in lists.keymaps) OptionItem(o.id, o.label)],
        selectedId: state.keymap,
        onSelected: cubit.selectKeymap,
        searchable: true,
        searchHint: 'Search layouts',
      ),
    );
  }
}

/// Page 3: time zone.
class TimezoneScreen extends StatelessWidget {
  const TimezoneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    final state = context.watch<OnboardingCubit>().state;
    final lists = state.lists!;
    return StepScaffold(
      title: 'Time zone',
      subtitle: 'Where are you?',
      stepIndex: 2,
      stepCount: kStepCount,
      onBack: cubit.back,
      onNext: cubit.next,
      child: OptionList(
        items: [
          for (final z in lists.timezones)
            OptionItem(z, z.replaceAll('_', ' ').replaceAll('/', ' / ')),
        ],
        selectedId: state.timezone,
        onSelected: cubit.selectTimezone,
        searchable: true,
        searchHint: 'Search cities',
      ),
    );
  }
}
