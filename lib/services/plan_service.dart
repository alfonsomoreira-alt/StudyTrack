import 'package:firebase_auth/firebase_auth.dart';

import 'api_client.dart';

/// Limites de demonstracao por plano. O plano atual vem do perfil
/// confirmado pela API/Supabase, nunca de uma chave local independente.
class PlanService {
  static const int limiteTareasFree = 5;
  static const int limiteTareasPro = 10;
  static const int limiteRutasFree = 3;
  static const int limiteRutasPro = 10;

  static String normalizarPlan(Object? valor) {
    final plan = valor?.toString().trim().toLowerCase();
    if (plan == 'pro' || plan == 'premium') return plan!;
    return 'gratis';
  }

  static String get planActual {
    final api = ApiClient.instance;
    final uid = FirebaseAuth.instance.currentUser?.uid;

    // No habilitar beneficios de una sesión anterior o sin autenticación.
    if (uid == null || api.firebaseUid != uid) return 'gratis';

    final perfil = api.estado['perfil'];
    if (perfil is! Map) return 'gratis';

    return normalizarPlan(perfil['plan']);
  }

  static String get nombrePlanActual {
    switch (planActual) {
      case 'pro':
        return 'Pro';
      case 'premium':
        return 'Premium';
      default:
        return 'Gratis';
    }
  }

  static int? limiteTareasParaPlan(String plan) {
    switch (normalizarPlan(plan)) {
      case 'pro':
        return limiteTareasPro;
      case 'premium':
        return null; // Sin límite de demostración.
      default:
        return limiteTareasFree;
    }
  }

  static int? limiteRutasParaPlan(String plan) {
    switch (normalizarPlan(plan)) {
      case 'pro':
        return limiteRutasPro;
      case 'premium':
        return null; // Sin límite de demostración.
      default:
        return limiteRutasFree;
    }
  }

  static int? get limiteTareasActual => limiteTareasParaPlan(planActual);
  static int? get limiteRutasActual => limiteRutasParaPlan(planActual);

  static bool get premiumActivo => planActual == 'premium';

  static bool puedeCrearTarea(int cantidadActual) {
    final limite = limiteTareasActual;
    return limite == null || cantidadActual < limite;
  }

  static bool puedeCalcularRuta(int rutasCalculadasHoy) {
    final limite = limiteRutasActual;
    return limite == null || rutasCalculadasHoy < limite;
  }
}
