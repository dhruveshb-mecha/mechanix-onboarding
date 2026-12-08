import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubit/onboarding_cubit.dart';
import '../../cubit/onboarding_state.dart';
import '../widgets/labeled_field.dart';
import '../widgets/step_scaffold.dart';
import 'selection_screens.dart';

/// Page 4: who are you. Full name, username, password. The first account is
/// always an administrator (root is locked on this system).
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late final TextEditingController _name;
  late final TextEditingController _user;
  late final TextEditingController _password;
  late final TextEditingController _confirm;
  final _nameFocus = FocusNode();
  final _userFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final s = context.read<OnboardingCubit>().state;
    _name = TextEditingController(text: s.fullName);
    _user = TextEditingController(text: s.username);
    _password = TextEditingController(text: s.password);
    _confirm = TextEditingController(text: s.passwordConfirmation);
    // `autofocus` is not honoured by the eLinux embedder, so ask explicitly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _user, _password, _confirm]) {
      c.dispose();
    }
    for (final f in [_nameFocus, _userFocus, _passwordFocus, _confirmFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    return BlocConsumer<OnboardingCubit, OnboardingState>(
      listenWhen: (a, b) => a.username != b.username,
      listener: (context, state) {
        // Keep the box in step with the name-derived suggestion.
        if (_user.text != state.username) _user.text = state.username;
      },
      builder: (context, state) {
        final nameShown = state.fullName.isNotEmpty;
        return StepScaffold(
          title: 'About you',
          subtitle: 'This will be the administrator account',
          stepIndex: 3,
          stepCount: kStepCount,
          onBack: cubit.back,
          onNext: cubit.accountValid ? cubit.next : null,
          error: state.errorField == 'password' ? state.errorMessage : null,
          child: SingleChildScrollView(
            child: Column(
              children: [
                LabeledField(
                  label: 'Full name',
                  controller: _name,
                  focusNode: _nameFocus,
                  onChanged: cubit.setFullName,
                  onSubmitted: (_) => _userFocus.requestFocus(),
                  error: nameShown ? cubit.fullNameError : null,
                ),
                LabeledField(
                  label: 'Username',
                  controller: _user,
                  focusNode: _userFocus,
                  onChanged: cubit.setUsername,
                  onSubmitted: (_) => _passwordFocus.requestFocus(),
                  error: state.username.isNotEmpty
                      ? cubit.usernameProblem
                      : null,
                ),
                LabeledField(
                  label: 'Password',
                  controller: _password,
                  focusNode: _passwordFocus,
                  obscure: true,
                  onChanged: cubit.setPassword,
                  onSubmitted: (_) => _confirmFocus.requestFocus(),
                  error: state.passwordError ??
                      (state.password.isNotEmpty ? cubit.passwordProblem : null),
                ),
                LabeledField(
                  label: 'Confirm password',
                  controller: _confirm,
                  focusNode: _confirmFocus,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  onChanged: cubit.setPasswordConfirmation,
                  onSubmitted: (_) {
                    if (cubit.accountValid) cubit.next();
                  },
                  error: state.passwordConfirmation.isNotEmpty
                      ? cubit.confirmationProblem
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
