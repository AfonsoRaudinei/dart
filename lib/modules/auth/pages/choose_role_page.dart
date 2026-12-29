import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/ui/components/brand/soloforte_lockup.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

import '../../../core/router/app_routes.dart';
import '../services/auth_service.dart';
import '../widgets/register_role_selector.dart';

class ChooseRolePage extends ConsumerStatefulWidget {
  const ChooseRolePage({super.key});

  @override
  ConsumerState<ChooseRolePage> createState() => _ChooseRolePageState();
}

class _ChooseRolePageState extends ConsumerState<ChooseRolePage> {
  String _role = 'produtor';
  bool _isLoading = false;

  Future<void> _handleContinue() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      await ref.read(authServiceProvider.notifier).confirmUserRole(_role);
      if (!mounted) return;
      context.go(AppRoutes.map);
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceAll('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFFFF3B30),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Center(
                child: SoloForteLockup(
                  markHeight: 44,
                  textColor: context.premiumTextPrimary,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'Escolha seu perfil',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: context.premiumTextPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Isso define como o SoloForte funciona para você.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.premiumTextSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              RegisterRoleSelector(
                value: _role,
                onChanged: (role) => setState(() => _role = role),
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                key: const Key('choose_role_submit'),
                onPressed: _isLoading ? null : _handleContinue,
                child: _isLoading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Continuar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}