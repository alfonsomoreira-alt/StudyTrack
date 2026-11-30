import 'package:flutter_test/flutter_test.dart';
import 'package:studytrack/services/plan_service.dart';

void main() {
  group('Normalização de planos', () {
    test('Free e valores desconhecidos são grátis', () {
      expect(PlanService.normalizarPlan(null), 'gratis');
      expect(PlanService.normalizarPlan('free'), 'gratis');
      expect(PlanService.normalizarPlan('gratis'), 'gratis');
      expect(PlanService.normalizarPlan('inesperado'), 'gratis');
    });

    test('Pro e Premium são reconhecidos', () {
      expect(PlanService.normalizarPlan('PRO'), 'pro');
      expect(PlanService.normalizarPlan(' Premium '), 'premium');
    });
  });

  group('Limites por plano', () {
    test('Gratis: cinco tarefas e três rotas por dia', () {
      expect(PlanService.limiteTareasParaPlan('gratis'), 5);
      expect(PlanService.limiteRutasParaPlan('gratis'), 3);
    });

    test('Pro: dez tarefas e dez rotas por dia', () {
      expect(PlanService.limiteTareasParaPlan('pro'), 10);
      expect(PlanService.limiteRutasParaPlan('pro'), 10);
    });

    test('Premium: sem limite local de tarefas ou rotas', () {
      expect(PlanService.limiteTareasParaPlan('premium'), isNull);
      expect(PlanService.limiteRutasParaPlan('premium'), isNull);
    });
  });
}
