import 'package:flutter/material.dart';

import '../services/plan_service.dart';
import 'paywall_screen.dart';

/// Pantalla de compatibilidad para enlaces anteriores.
/// La selección real se gestiona en PaywallScreen y se guarda vía API.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  static const Color bordo = Color(0xFF670810);

  @override
  Widget build(BuildContext context) {
    final plan = PlanService.nombrePlanActual;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi plan'),
        backgroundColor: bordo,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.workspace_premium_outlined, color: bordo, size: 64),
              const SizedBox(height: 16),
              Text(
                'Plan actual: $plan',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                'Los planes se aplican a la cuenta y los beneficios '
                'se administran desde la pantalla de suscripciones.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => const PaywallScreen(),
                  ),
                ),
                style: FilledButton.styleFrom(backgroundColor: bordo),
                icon: const Icon(Icons.tune),
                label: const Text('Ver y cambiar planes'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Demostración académica: no se realizan cobros reales.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
