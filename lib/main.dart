import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart'; // PACOTE DE MENSAGENS
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';
import 'login_screen.dart';
import 'exchange_screen.dart';

// Função para processar mensagens quando o app está fechado (em background)
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint("Mensagem recebida em background: ${message.messageId}");
}

void main() async {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  
  await Firebase.initializeApp();
  
  // Inicializar o Push Notification
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  
  // Pedir permissão ao utilizador (Especialmente para iOS e novos Androids)
  FirebaseMessaging messaging = FirebaseMessaging.instance;
  await messaging.requestPermission(
    alert: true,
    announcement: false,
    badge: true,
    carPlay: false,
    criticalAlert: false,
    provisional: false,
    sound: true,
  );

  await Future.delayed(const Duration(seconds: 3));
  
  FlutterNativeSplash.remove();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Vip's Corretora",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.green, brightness: Brightness.dark),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _isLoading = true;
  Widget _homeWidget = const LoginScreen();

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    User? user = FirebaseAuth.instance.currentUser;
    
    if (user == null) {
      setState(() {
        _homeWidget = const LoginScreen();
        _isLoading = false;
      });
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    bool biometriaAtivada = prefs.getBool('biometria_ativada') ?? false;

    if (biometriaAtivada) {
      final LocalAuthentication auth = LocalAuthentication();
      bool canAuthenticate = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      
      if (canAuthenticate) {
        try {
          bool didAuthenticate = await auth.authenticate(
            localizedReason: 'Desbloqueie para aceder à Vip\'s',
            options: const AuthenticationOptions(stickyAuth: true, biometricOnly: true),
          );
          if (didAuthenticate) {
            setState(() => _homeWidget = const ExchangeScreen());
          } else {
            setState(() => _homeWidget = const LoginScreen());
          }
        } catch (e) {
          setState(() => _homeWidget = const LoginScreen());
        }
      } else {
         setState(() => _homeWidget = const ExchangeScreen());
      }
    } else {
      setState(() => _homeWidget = const ExchangeScreen());
    }
    
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A1F0A), 
        body: Center(child: CircularProgressIndicator(color: Colors.green))
      );
    }
    return _homeWidget;
  }
}