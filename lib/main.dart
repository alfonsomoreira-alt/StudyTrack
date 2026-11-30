import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/gps_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/plan_screen.dart';
import 'theme_controller.dart';
import 'services/language_controller.dart';
import 'services/notification_service.dart';
import 'l10n/app_localizations.dart';

bool get _esAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await StudyTrackThemeController.inicializar();
  await languageController.loadSavedLanguage();
  await initializeDateFormatting('es');
  await initializeDateFormatting('pt');
  await initializeDateFormatting('pt_BR');

  if (_esAndroid) {
    try {
      await NotificationService.initialize();
      debugPrint('StudyTrack: notificaciones locales inicializadas.');
    } catch (error) {
      debugPrint('Error al iniciar notificaciones locales: $error');
    }

    await _configurarFirebaseMessaging();
  }

  runApp(const StudyTrackApp());
}

Future<void> _configurarFirebaseMessaging() async {
  try {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('Permiso FCM: ${settings.authorizationStatus}');

    try {
      final token = await FirebaseMessaging.instance.getToken();
      debugPrint('Token FCM disponible: ${token != null}');
      // Si se necesita enviar notificaciones por usuario,
      // el token debe asociarse de forma segura a su cuenta.
    } catch (error) {
      debugPrint('No se pudo obtener el token FCM: $error');
    }

    FirebaseMessaging.onMessage.listen((message) async {
      final titulo = message.notification?.title ??
          message.data['title']?.toString() ??
          'StudyTrack';
      final mensaje = message.notification?.body ??
          message.data['body']?.toString() ??
          'Tenés una nueva notificación';

      try {
        await NotificationService.mostrarNotificacion(
          id: DateTime.now().millisecondsSinceEpoch.remainder(2147483647),
          titulo: titulo,
          mensaje: mensaje,
        );
      } catch (error) {
        debugPrint('Error al mostrar mensaje FCM: $error');
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('Notificación FCM abierta: ${message.messageId}');
      // La navegación al contenido de la notificación se puede
      // conectar aquí cuando definamos las rutas de la app.
    });
  } catch (error) {
    debugPrint('No se pudo configurar Firebase Messaging: $error');
  }
}

class StudyTrackApp extends StatelessWidget {
  const StudyTrackApp({super.key});

  static const Color bordo = Color(0xFF670810);
  static const Color rojoModoOscuro = Color(0xFFD65A68);

  ThemeData get temaClaro => ThemeData(
        useMaterial3: true,
        fontFamily: 'Arial',
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: bordo,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8F8F8),
        appBarTheme: const AppBarTheme(
          backgroundColor: bordo,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        dividerColor: Colors.black12,
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

  ThemeData get temaOscuro => ThemeData(
        useMaterial3: true,
        fontFamily: 'Arial',
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: bordo,
          brightness: Brightness.dark,
        ).copyWith(
          primary: rojoModoOscuro,
          onPrimary: Colors.black,
          surface: const Color(0xFF1E1E1E),
          onSurface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFF121212),
        appBarTheme: const AppBarTheme(
          backgroundColor: rojoModoOscuro,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        dividerColor: Colors.white24,
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: languageController,
      builder: (context, child) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: StudyTrackThemeController.themeMode,
          builder: (context, modoActual, child) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'StudyTrack',
              theme: temaClaro,
              darkTheme: temaOscuro,
              themeMode: modoActual,
              locale: languageController.locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const LoginScreen(),
            );
          },
        );
      },
    );
  }
}

/// Navegación secundaria disponible para integrar tras el inicio de sesión.
/// No sustituye el Dashboard existente hasta revisar su navegación.
class StudyTrackHome extends StatefulWidget {
  const StudyTrackHome({super.key});

  @override
  State<StudyTrackHome> createState() => _StudyTrackHomeState();
}

class _StudyTrackHomeState extends State<StudyTrackHome> {
  int selectedIndex = 0;

  static const List<Widget> screens = [
    GpsScreen(),
    TasksScreen(),
    PlanScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final esquema = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: esquema.surface,
        selectedItemColor: color,
        unselectedItemColor: esquema.onSurface.withValues(alpha: 0.6),
        currentIndex: selectedIndex,
        onTap: (index) {
          if (selectedIndex != index) {
            setState(() => selectedIndex = index);
          }
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.location_on_outlined),
            activeIcon: Icon(Icons.location_on),
            label: 'GPS',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.check_box_outlined),
            activeIcon: Icon(Icons.check_box),
            label: 'Tareas',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.workspace_premium_outlined),
            activeIcon: Icon(Icons.workspace_premium),
            label: 'Mi plan',
          ),
        ],
      ),
    );
  }
}
