import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'exchange_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  
  final LocalAuthentication auth = LocalAuthentication();
  bool _hardwareSuportaBiometria = false;
  bool _usuarioAtivouBiometria = false;

  @override
  void initState() {
    super.initState();
    _verificarConfiguracaoBiometria();
  }

  Future<void> _verificarConfiguracaoBiometria() async {
    bool canAuthenticate = await auth.canCheckBiometrics || await auth.isDeviceSupported();
    
    if (canAuthenticate) {
      setState(() => _hardwareSuportaBiometria = true);
      
      final prefs = await SharedPreferences.getInstance();
      bool ativada = prefs.getBool('biometria_ativada') ?? false;
      User? currentUser = FirebaseAuth.instance.currentUser;
      
      if (ativada && currentUser != null) {
        setState(() => _usuarioAtivouBiometria = true);
        _loginComBiometria(); 
      }
    }
  }

  Future<void> _loginComBiometria() async {
    try {
      bool didAuthenticate = await auth.authenticate(
        localizedReason: 'Confirme a sua identidade para aceder à Vip\'s',
        options: const AuthenticationOptions(stickyAuth: true, biometricOnly: true),
      );
      if (didAuthenticate && mounted) {
        _irParaCalculadora();
      }
    } catch (e) {
      // Ignora se cancelar
    }
  }

  // --- NOVA FUNÇÃO: POP-UP APÓS LOGIN ---
  Future<void> _perguntarSobreBiometria() async {
    if (!_hardwareSuportaBiometria) {
       _irParaCalculadora();
       return;
    }

    final prefs = await SharedPreferences.getInstance();
    bool jaPerguntou = prefs.getBool('ja_perguntou_biometria') ?? false;
    bool ativada = prefs.getBool('biometria_ativada') ?? false;

    if (jaPerguntou || ativada) {
       _irParaCalculadora();
       return;
    }

    if (!mounted) return;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF142914),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.fingerprint, color: Colors.green, size: 30),
            SizedBox(width: 10),
            Text("Acesso Rápido", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text("Deseja ativar o acesso por biometria (impressão digital ou Face ID) para não precisar de digitar a senha nas próximas vezes?", style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () async {
              await prefs.setBool('ja_perguntou_biometria', true);
              await prefs.setBool('biometria_ativada', false);
              if (mounted) { Navigator.pop(context); _irParaCalculadora(); }
            },
            child: const Text("Agora Não", style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
            onPressed: () async {
              await prefs.setBool('ja_perguntou_biometria', true);
              await prefs.setBool('biometria_ativada', true);
              if (mounted) { Navigator.pop(context); _irParaCalculadora(); }
            },
            child: const Text("Sim, Ativar", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ]
      )
    );
  }

  void _irParaCalculadora() {
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ExchangeScreen()));
  }

  Future<void> _loginComGoogle() async {
    setState(() => _isLoading = true);
    try {
      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      final GoogleSignInAuthentication? googleAuth = await googleUser?.authentication;

      if (googleAuth != null) {
        final credential = GoogleAuthProvider.credential(accessToken: googleAuth.accessToken, idToken: googleAuth.idToken);
        await FirebaseAuth.instance.signInWithCredential(credential);
        _perguntarSobreBiometria(); // Chama a pergunta após o Google
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Falha no login com Google.")));
    }
  }

  Future<void> _fazerLogin() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Preencha todos os campos!"), backgroundColor: Colors.red));
      return;
    }
    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: _emailController.text.trim(), password: _passwordController.text.trim());
      _perguntarSobreBiometria(); // Chama a pergunta após login normal
    } on FirebaseAuthException catch (e) {
      setState(() => _isLoading = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("E-mail ou senha incorretos."), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1F0A),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                Image.asset('assets/images/logo_vips.png', height: 100),
                const SizedBox(height: 40),
                const Text("Bem-vindo à Vip's", style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 30),
                
                TextField(
                  controller: _emailController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: "E-mail", labelStyle: const TextStyle(color: Colors.green),
                    filled: true, fillColor: Colors.white.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: "Senha", labelStyle: const TextStyle(color: Colors.green),
                    filled: true, fillColor: Colors.white.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 30),
                
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                    onPressed: _isLoading ? null : _fazerLogin,
                    child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("ENTRAR", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ),
                
                if (_usuarioAtivouBiometria) ...[
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green[900], shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                      onPressed: _loginComBiometria,
                      icon: const Icon(Icons.fingerprint, color: Colors.white, size: 28),
                      label: const Text("Entrar com Biometria", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
                
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white24), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                    onPressed: _isLoading ? null : _loginComGoogle,
                    icon: Image.network('https://upload.wikimedia.org/wikipedia/commons/c/c1/Google_Logo.png', height: 20),
                    label: const Text("Entrar com Google", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
                  ),
                ),

                const SizedBox(height: 20),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen())),
                  child: const Text("Não tem uma conta? Cadastre-se", style: TextStyle(color: Colors.white70)),
                ),
                
                const SizedBox(height: 50),
                
                InkWell(
                  onTap: () => launchUrl(Uri.parse("https://peacemanagement.com.br/"), mode: LaunchMode.externalApplication),
                  child: const Padding(
                    padding: EdgeInsets.all(10.0),
                    child: Text("Desenvolvido por Peace Management", style: TextStyle(color: Colors.white38, fontSize: 12, decoration: TextDecoration.none)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}