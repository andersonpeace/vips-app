import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:marquee/marquee.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart'; 
import 'package:shared_preferences/shared_preferences.dart'; 
import 'package:fl_chart/fl_chart.dart'; 
import 'dart:convert';
import 'login_screen.dart'; 
import 'admin_screen.dart';

class ExchangeScreen extends StatefulWidget {
  const ExchangeScreen({super.key});

  @override
  State<ExchangeScreen> createState() => _ExchangeScreenState();
}

class _ExchangeScreenState extends State<ExchangeScreen> {
  final _inputController = TextEditingController(text: "1000.00");
  final _alertaController = TextEditingController();
  
  bool ehCompra = true;
  bool alertaAtivo = false;
  bool isOffline = false; 
  String dataUltimaCotacao = "";
  
  // Controle da Biometria na Gaveta
  bool _biometriaAtivada = false;
  
  String produtoSelecionado = 'especie'; 
  String moedaSelecionada = 'USD';
  List<String> listaMoedas = ['USD', 'EUR', 'GBP']; 
  
  Map<String, double> cotacoesAsk = {};
  Map<String, double> cotacoesBid = {};

  List<FlSpot> chartData = [];
  bool isChartLoading = false;
  double minChartY = 0;
  double maxChartY = 10;

  Map<String, dynamic> spreadsAdmin = {};
  double deliveryFixoAdmin = 30.00;
  
  String statusLoja = 'auto';
  String hrAberturaStr = '09:00';
  String hrFechamentoStr = '18:00';
  List<String> diasFunc = ['1', '2', '3', '4', '5'];
  
  String marketNews = "📊 A ligar aos mercados globais...   ";

  @override
  void initState() {
    super.initState();
    _buscarConfiguracoesFirebase();
    _carregarConfigsLocais();
  }

  Future<void> _carregarConfigsLocais() async {
    final prefs = await SharedPreferences.getInstance();
    if(mounted) {
      setState(() {
        _biometriaAtivada = prefs.getBool('biometria_ativada') ?? false;
      });
    }
  }

  void _buscarConfiguracoesFirebase() {
    FirebaseFirestore.instance.collection('config').doc('taxas_v2').snapshots().listen((doc) {
      if (doc.exists && mounted) {
        setState(() {
          spreadsAdmin = doc.data()?['spreads'] ?? {};
          deliveryFixoAdmin = (doc.data()?['delivery'] ?? 30.0).toDouble();
          
          statusLoja = doc.data()?['status_loja'] ?? 'auto';
          hrAberturaStr = doc.data()?['hr_abertura'] ?? '09:00';
          hrFechamentoStr = doc.data()?['hr_fechamento'] ?? '18:00';
          if (doc.data()?['dias_func'] != null) {
            diasFunc = List<String>.from(doc.data()?['dias_func']);
          }

          if (spreadsAdmin.isNotEmpty) {
            listaMoedas = spreadsAdmin.keys.toList();
            if (!listaMoedas.contains(moedaSelecionada)) {
              moedaSelecionada = listaMoedas.first;
            }
          }
        });
        _fetchMarketData(); 
        _fetchChartData(moedaSelecionada); 
      }
    });
  }

  bool _isStoreOpen() {
    if (statusLoja == 'aberta') return true;
    if (statusLoja == 'fechada') return false;
    
    DateTime now = DateTime.now();
    int weekday = now.weekday; 
    int dbWeekday = weekday == 7 ? 0 : weekday; 
    
    if (!diasFunc.contains(dbWeekday.toString())) return false;

    String currentTime = "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";
    if (currentTime.compareTo(hrAberturaStr) >= 0 && currentTime.compareTo(hrFechamentoStr) <= 0) {
      return true;
    }
    return false;
  }

  Future<void> _fetchChartData(String moeda) async {
    setState(() => isChartLoading = true);
    try {
      final response = await http.get(Uri.parse('https://economia.awesomeapi.com.br/json/daily/$moeda-BRL/7'));
      if (response.statusCode == 200) {
        List<dynamic> data = json.decode(response.body);
        List<FlSpot> spots = [];
        double min = 9999;
        double max = 0;
        
        for (int i = 0; i < data.length; i++) {
          double val = double.parse(data[data.length - 1 - i]['ask']);
          spots.add(FlSpot(i.toDouble(), val));
          if (val < min) min = val;
          if (val > max) max = val;
        }

        if (mounted) {
          setState(() {
            chartData = spots;
            minChartY = min - (min * 0.01); 
            maxChartY = max + (max * 0.01); 
            isChartLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => isChartLoading = false);
    }
  }

  Future<void> _fetchMarketData() async {
    String quotesText = "";
    String newsText = "";
    final String tokenApi = "e19428eedd145b44838a0e31e93d0d7e1657d3e9562d7d62c753310e3095d7a5";
    String moedasQuery = listaMoedas.map((m) => "$m-BRL").join(',');
    final prefs = await SharedPreferences.getInstance();

    try {
      final resCota = await http.get(Uri.parse('https://economia.awesomeapi.com.br/last/$moedasQuery?token=$tokenApi')).timeout(const Duration(seconds: 5));
      
      if (resCota.statusCode == 200) {
        final data = json.decode(resCota.body);
        await prefs.setString('cache_cotacoes', resCota.body);
        
        DateTime agora = DateTime.now();
        String dataHora = "${agora.day.toString().padLeft(2,'0')}/${agora.month.toString().padLeft(2,'0')} às ${agora.hour.toString().padLeft(2,'0')}:${agora.minute.toString().padLeft(2,'0')}";
        await prefs.setString('cache_data_hora', dataHora);

        if(mounted) {
          setState(() {
            isOffline = false;
            for (String moeda in listaMoedas) {
              String key = "${moeda}BRL";
              if (data[key] != null) {
                cotacoesAsk[moeda] = double.parse(data[key]['ask']);
                cotacoesBid[moeda] = double.parse(data[key]['bid']);
              }
            }
          });
        }
        quotesText = "💰 COTAÇÕES: USD R\$ ${cotacoesAsk['USD']?.toStringAsFixed(4) ?? '---'}  |  EUR R\$ ${cotacoesAsk['EUR']?.toStringAsFixed(4) ?? '---'}  |  ";
      }
    } catch (e) {
      String? cache = prefs.getString('cache_cotacoes');
      String? ultimaData = prefs.getString('cache_data_hora');
      
      if (cache != null && mounted) {
        final data = json.decode(cache);
        setState(() {
          isOffline = true;
          dataUltimaCotacao = ultimaData ?? "Recentemente";
          for (String moeda in listaMoedas) {
            String key = "${moeda}BRL";
            if (data[key] != null) {
              cotacoesAsk[moeda] = double.parse(data[key]['ask']);
              cotacoesBid[moeda] = double.parse(data[key]['bid']);
            }
          }
        });
        quotesText = "⚠️ MODO OFFLINE (Sem conexão) | ";
      } else {
        quotesText = "💰 VIP'S CORRETORA DE CÂMBIO - ERRO DE CONEXÃO  |  ";
      }
    }

    try {
      final resNews = await http.get(Uri.parse('https://api.rss2json.com/v1/api.json?rss_url=https://br.investing.com/rss/news_economy.rss')).timeout(const Duration(seconds: 3));
      if (resNews.statusCode == 200) {
        final data = json.decode(resNews.body);
        List items = data['items'];
        newsText = items.take(8).map((item) => "📰 ${item['title']}").join('  |  ');
      }
    } catch (e) {
      newsText = "📰 Mantenha-se atualizado sobre o mercado financeiro com a Vip's.";
    }

    if (mounted) setState(() => marketNews = "$quotesText  $newsText   ");
  }

  double _getSpreadAtual() {
    if (spreadsAdmin[moedaSelecionada] == null) return 0.033; 
    String operacao = ehCompra ? "venda" : "compra"; 
    String key = "${operacao}_$produtoSelecionado";
    return (spreadsAdmin[moedaSelecionada][key] ?? 0.033).toDouble();
  }

  void _compartilharCotacao(double total, double iofValor, double taxaFinal) {
    String operacao = ehCompra ? "Compra de" : "Venda de";
    String produtoStr = produtoSelecionado.toUpperCase();
    
    String msg = "💰 *Cotação Vip's Corretora*\n\n"
        "Simulei esta $operacao $produtoStr no App da Vip's:\n\n"
        "💵 *Moeda:* $moedaSelecionada\n"
        "🔢 *Quantidade:* ${_inputController.text}\n"
        "📊 *Taxa Pura:* R\$ ${taxaFinal.toStringAsFixed(4)}\n"
        "🧾 *IOF:* R\$ ${iofValor.toStringAsFixed(2)}\n"
        "✅ *TOTAL:* R\$ ${total.toStringAsFixed(2)}\n\n"
        "📱 Baixe o app e faça também a sua cotação: https://vipscc.com.br";
        
    Share.share(msg);
  }

  Future<void> _abrirFormularioNativoPF(double total, double iofValor, double taxaFinal, double delivery, double swift) async {
    final nomeController = TextEditingController();
    final cpfController = TextEditingController();
    File? documentoSelecionado;
    bool isUploading = false;
    final picker = ImagePicker();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF142914),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (BuildContext modalContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                top: 24, left: 24, right: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Identificação Rápida", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  const Text("Para agilizar a sua reserva, preencha os dados e anexe o seu documento.", style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 20),
                  
                  TextField(
                    controller: nomeController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "Nome Completo", labelStyle: const TextStyle(color: Colors.green),
                      filled: true, fillColor: Colors.white.withOpacity(0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 15),
                  
                  TextField(
                    controller: cpfController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "CPF", labelStyle: const TextStyle(color: Colors.green),
                      filled: true, fillColor: Colors.white.withOpacity(0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.green.withOpacity(0.5), width: 1),
                      borderRadius: BorderRadius.circular(15),
                      color: Colors.white.withOpacity(0.02)
                    ),
                    child: Column(
                      children: [
                        if (documentoSelecionado != null)
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle, color: Colors.green),
                              SizedBox(width: 10),
                              Text("Documento Anexado!", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ],
                          )
                        else
                          const Text("Nenhum documento anexado", style: TextStyle(color: Colors.white54)),
                        
                        const SizedBox(height: 15),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.white10),
                              onPressed: () async {
                                final pickedFile = await picker.pickImage(source: ImageSource.camera, imageQuality: 70);
                                if (pickedFile != null) setModalState(() => documentoSelecionado = File(pickedFile.path));
                              },
                              icon: const Icon(Icons.camera_alt, color: Colors.white),
                              label: const Text("Câmara", style: TextStyle(color: Colors.white)),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.white10),
                              onPressed: () async {
                                final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                                if (pickedFile != null) setModalState(() => documentoSelecionado = File(pickedFile.path));
                              },
                              icon: const Icon(Icons.photo_library, color: Colors.white),
                              label: const Text("Galeria", style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        )
                      ],
                    ),
                  ),
                  const SizedBox(height: 25),

                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                      onPressed: isUploading ? null : () async {
                        if (nomeController.text.isEmpty || cpfController.text.isEmpty || documentoSelecionado == null) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Preencha todos os campos e anexe o documento!"), backgroundColor: Colors.red));
                          return;
                        }

                        setModalState(() => isUploading = true);

                        try {
                          String fileName = 'doc_${DateTime.now().millisecondsSinceEpoch}.jpg';
                          Reference firebaseStorageRef = FirebaseStorage.instance.ref().child('documentos_clientes/$fileName');
                          UploadTask uploadTask = firebaseStorageRef.putFile(documentoSelecionado!);
                          TaskSnapshot taskSnapshot = await uploadTask;
                          String downloadUrl = await taskSnapshot.ref.getDownloadURL();

                          _prepararEEnviarWhatsApp(nomeController.text, cpfController.text, downloadUrl, total, iofValor, taxaFinal, delivery, swift);
                          
                          if (mounted) Navigator.pop(modalContext);

                        } catch (e) {
                          setModalState(() => isUploading = false);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Erro ao enviar documento: $e"), backgroundColor: Colors.red));
                        }
                      },
                      child: isUploading 
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text("ENVIAR E FINALIZAR", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          }
        );
      }
    );
  }

  Future<void> _prepararEEnviarWhatsApp(String nome, String cpf, String docUrl, double total, double iofValor, double taxaFinal, double delivery, double swift) async {
    String operacao = ehCompra ? "COMPRA" : "VENDA";
    String produtoStr = produtoSelecionado.toUpperCase();
    
    String resumo = "Olá, solicitei uma reserva pelo App.\n\n"
        "*Cliente:* $nome\n"
        "*CPF:* $cpf\n\n"
        "*Produto:* $produtoStr\n"
        "*Operação:* $operacao\n"
        "*Moeda:* $moedaSelecionada\n"
        "*Quantidade:* ${_inputController.text}\n"
        "*Taxa aplicada:* R\$ ${taxaFinal.toStringAsFixed(4)}\n"
        "*IOF:* R\$ ${iofValor.toStringAsFixed(2)}\n";
        
    if(delivery > 0) resumo += "*Delivery:* R\$ ${delivery.toStringAsFixed(2)}\n";
    if(swift > 0) resumo += "*Tarifa Swift:* R\$ ${swift.toStringAsFixed(2)}\n";
        
    resumo += "*Total da Operação:* R\$ ${total.toStringAsFixed(2)}\n\n"
        "*📄 Documento Anexado:*\n$docUrl\n\n"
        "Aguardo orientações.";

    final Uri url = Uri.parse("https://wa.me/551151812192?text=${Uri.encodeComponent(resumo)}");
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Erro ao abrir WhatsApp")));
    }
  }

  Future<void> _enviarWhatsAppCalculadora(double total, double iofValor, double taxaFinal, String tipoCliente, double delivery, double swift) async {
    String operacao = ehCompra ? "COMPRA" : "VENDA";
    String produtoStr = produtoSelecionado.toUpperCase();
    String intro = "Olá, sou Pessoa Jurídica e gostaria de solicitar uma reserva:\n\n";

    String resumo = intro +
        "*Produto:* $produtoStr\n"
        "*Operação:* $operacao\n"
        "*Moeda:* $moedaSelecionada\n"
        "*Quantidade:* ${_inputController.text}\n"
        "*Taxa aplicada:* R\$ ${taxaFinal.toStringAsFixed(4)}\n"
        "*IOF:* R\$ ${iofValor.toStringAsFixed(2)}\n";
        
    if(delivery > 0) resumo += "*Delivery:* R\$ ${delivery.toStringAsFixed(2)}\n";
    if(swift > 0) resumo += "*Tarifa Swift:* R\$ ${swift.toStringAsFixed(2)}\n";
        
    resumo += "*Total da Operação:* R\$ ${total.toStringAsFixed(2)}\n\nAguardo orientações.";

    final Uri url = Uri.parse("https://wa.me/551151812192?text=${Uri.encodeComponent(resumo)}");
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Erro ao abrir WhatsApp")));
    }
  }

  Future<void> _enviarWhatsAppDireto(String servico) async {
    String texto = servico == 'remessa' 
        ? "Olá, gostaria de cotar uma Remessa Internacional."
        : "Olá, gostaria de cotar Seguro Viagem.";
        
    final Uri url = Uri.parse("https://wa.me/551151812192?text=${Uri.encodeComponent(texto)}");
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Erro ao abrir WhatsApp")));
    }
  }

  void _modalTipoCadastro(double total, double iofValor, double taxaFinal, double delivery, double swift) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF142914),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Selecione o seu perfil", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 30),
              ListTile(
                leading: const Icon(Icons.person, color: Colors.green, size: 35),
                title: const Text("Pessoa Física (PF)", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                subtitle: const Text("Envie a sua CNH/RG e fale connosco.", style: TextStyle(color: Colors.white70)),
                onTap: () {
                  Navigator.pop(context);
                  _abrirFormularioNativoPF(total, iofValor, taxaFinal, delivery, swift); 
                },
              ),
              const Divider(color: Colors.white24, height: 30),
              ListTile(
                leading: const Icon(Icons.business, color: Colors.green, size: 35),
                title: const Text("Pessoa Jurídica (PJ)", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                subtitle: const Text("Atendimento direto via WhatsApp.", style: TextStyle(color: Colors.white70)),
                onTap: () {
                  Navigator.pop(context);
                  _enviarWhatsAppCalculadora(total, iofValor, taxaFinal, "PJ", delivery, swift);
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      }
    );
  }

  Future<void> _fazerLogout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    bool lojaAberta = _isStoreOpen();
    
    double valorInput = double.tryParse(_inputController.text) ?? 0;
    
    double cotacaoMercado = ehCompra ? (cotacoesAsk[moedaSelecionada] ?? 5.20) : (cotacoesBid[moedaSelecionada] ?? 5.15);
    double spreadAtual = _getSpreadAtual();
    
    double taxaPura = ehCompra ? (cotacaoMercado * (1 + spreadAtual)) : (cotacaoMercado * (1 - spreadAtual));
    double valorConvertidoBase = valorInput * taxaPura;

    double iofPercent = 0.0;
    String iofLabel = "";
    
    if (ehCompra) {
      iofPercent = 0.035;  
      iofLabel = "3,50%";
    } else { 
      iofPercent = 0.0038;
      iofLabel = "0,38%";
    }
    
    double valorIof = valorConvertidoBase * iofPercent;
    
    double tarifaSwift = (produtoSelecionado == 'remessa' && ehCompra) ? (15.0 * taxaPura) : 0.0;
    
    double deliveryFee = 0.0;
    if (ehCompra && (produtoSelecionado == 'especie' || produtoSelecionado == 'cartao')) {
      double cotacaoUSD = cotacoesAsk['USD'] ?? 5.25;
      double valorEmUSD = (moedaSelecionada == 'USD') ? valorInput : (valorConvertidoBase / cotacaoUSD);
      deliveryFee = valorEmUSD >= 1000 ? 0.0 : deliveryFixoAdmin;
    }
    
    double totalGeral = ehCompra 
        ? (valorConvertidoBase + valorIof + deliveryFee + tarifaSwift) 
        : (valorConvertidoBase - valorIof); 
    if(totalGeral < 0) totalGeral = 0;
    
    double vetFinal = valorInput > 0 ? (totalGeral / valorInput) : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFF0A1F0A),
      endDrawer: _buildGavetaAlertas(),
      appBar: AppBar(
        title: Image.asset('assets/images/logo_vips.png', height: 40),
        backgroundColor: Colors.transparent, elevation: 0, centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.green), 
        actions: [
          if (FirebaseAuth.instance.currentUser?.email == 'andersoncpaz@outlook.com')
            IconButton(
              icon: const Icon(Icons.admin_panel_settings, color: Colors.green),
              tooltip: "Painel Admin",
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AdminScreen())),
            ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.green),
            tooltip: "Sair",
            onPressed: _fazerLogout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            if (isOffline)
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.orange[800], borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off, color: Colors.white),
                    const SizedBox(width: 10),
                    Expanded(child: Text("Sem Internet. A mostrar a última cotação recebida ($dataUltimaCotacao).", style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
                  ],
                ),
              ),

            const Text("Calculadora de Câmbio", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 25),
            
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _tabProduto("Moeda em Espécie", 'especie'),
                  _tabProduto("Cartão Pré-Pago", 'cartao'),
                  _tabProduto("Remessas", 'remessa'),
                  _tabProduto("Seguro Viagem", 'seguro'),
                ],
              ),
            ),
            const SizedBox(height: 25),

            if (produtoSelecionado == 'seguro') ...[
              Container(
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    Image.asset('assets/images/GTA.png', height: 80),
                    const SizedBox(height: 20),
                    const Text("Seguro Viagem GTA", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    const Text("Para a sua tranquilidade, fale diretamente com a nossa equipa especializada.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, height: 1.5)),
                    const SizedBox(height: 30),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], minimumSize: const Size(double.infinity, 55)),
                      onPressed: () => _enviarWhatsAppDireto('seguro'),
                      icon: const Icon(Icons.chat, color: Colors.white), label: const Text("FALAR COM ESPECIALISTA", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    )
                  ],
                )
              )
            ]
            else if (!lojaAberta) ...[
              Container(
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white10)),
                child: const Column(
                  children: [
                    Text("🔒", style: TextStyle(fontSize: 48)),
                    SizedBox(height: 20),
                    Text("Mercado Encerrado", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                    SizedBox(height: 10),
                    Text("A nossa calculadora de câmbio funciona em horário comercial. Voltaremos em breve.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 16, height: 1.5)),
                  ],
                ),
              )
            ]
            else if (produtoSelecionado == 'remessa') ...[
              Container(
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    const Icon(Icons.account_balance, color: Colors.green, size: 60),
                    const SizedBox(height: 20),
                    const Text("Remessas Internacionais", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 15),
                    const Text("• Manutenção de residente até \$10.000 USD (ou equivalente)\n\n• Disponibilidade no exterior até \$25.000 USD\n\n*Para valores superiores, será exigida a comprovação de capacidade financeira.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, height: 1.5)),
                    const SizedBox(height: 30),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], minimumSize: const Size(double.infinity, 55)),
                      onPressed: () => _enviarWhatsAppDireto('remessa'),
                      icon: const Icon(Icons.chat, color: Colors.white), label: const Text("COTAR VIA WHATSAPP", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    )
                  ],
                )
              )
            ]
            else ...[
              Row(
                children: [
                  _tabOperacao("EU QUERO COMPRAR", true),
                  _tabOperacao("EU QUERO VENDER", false),
                ],
              ),
              const SizedBox(height: 25),

              _cardInputCustom(ehCompra ? "Moeda que precisa" : "Moeda que vende"),
              const Icon(Icons.swap_vert, color: Colors.green, size: 40),
              _cardSaida(ehCompra ? "Total a pagar" : "Total a receber", "BRL", totalGeral),

              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.02), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Tendência $moedaSelecionada (7 dias)", style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 15),
                    if (isChartLoading)
                      const Center(child: CircularProgressIndicator(color: Colors.green))
                    else if (chartData.isNotEmpty)
                      SizedBox(
                        height: 100,
                        child: LineChart(
                          LineChartData(
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            minX: 0, maxX: 6,
                            minY: minChartY, maxY: maxChartY,
                            lineBarsData: [
                              LineChartBarData(
                                spots: chartData,
                                isCurved: true,
                                color: Colors.green,
                                barWidth: 3,
                                isStrokeCapRound: true,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: Colors.green.withOpacity(0.2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const Center(child: Text("Gráfico indisponível", style: TextStyle(color: Colors.white54))),
                  ],
                ),
              ),

              const SizedBox(height: 30),
              
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    _info("Taxa Pura", "R\$ ${taxaPura.toStringAsFixed(4)}", destaque: true),
                    const SizedBox(height: 10),
                    _info("IOF ($iofLabel)", "${ehCompra ? '+' : '-'} R\$ ${valorIof.toStringAsFixed(2)}"),
                    
                    if (ehCompra)
                      _info("Delivery", "R\$ ${deliveryFee.toStringAsFixed(2)}"),

                    const Divider(color: Colors.white24, height: 30),
                    _info(ehCompra ? "Total a pagar (BRL)" : "Total a receber (BRL)", "R\$ ${totalGeral.toStringAsFixed(2)}", destaque: true),
                    _info("VET Final", "R\$ ${vetFinal.toStringAsFixed(4)}", small: true),
                    
                    const SizedBox(height: 15),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.green), minimumSize: const Size(double.infinity, 40)),
                      onPressed: () => _compartilharCotacao(totalGeral, valorIof, taxaPura),
                      icon: const Icon(Icons.share, color: Colors.green, size: 18),
                      label: const Text("Compartilhar esta cotação", style: TextStyle(color: Colors.green)),
                    )
                  ],
                ),
              ),
              
              const SizedBox(height: 30),
              
              SizedBox(
                width: double.infinity,
                height: 60,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                  onPressed: () => _modalTipoCadastro(totalGeral, valorIof, taxaPura, deliveryFee, tarifaSwift),
                  icon: const Icon(Icons.chat_bubble_outline, color: Colors.white),
                  label: const Text("SOLICITAR RESERVA", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white, letterSpacing: 1)),
                ),
              ),
            ],
            
            const SizedBox(height: 35), 
            
            Container(
              height: 45,
              decoration: BoxDecoration(color: const Color(0xFF142914), borderRadius: BorderRadius.circular(20)),
              child: Row(
                children: [
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 15), child: Icon(Icons.campaign, color: Colors.green, size: 20)),
                  Expanded(
                    child: Marquee(
                      text: marketNews,
                      style: const TextStyle(color: Colors.white70, fontSize: 14),
                      scrollAxis: Axis.horizontal, blankSpace: 50.0, velocity: 40.0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _tabProduto(String label, String id) {
    bool ativo = produtoSelecionado == id;
    return GestureDetector(
      onTap: () => setState(() => produtoSelecionado = id),
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          color: ativo ? Colors.green : Colors.transparent,
          border: Border.all(color: Colors.green),
          borderRadius: BorderRadius.circular(20)
        ),
        child: Text(label, style: TextStyle(color: ativo ? Colors.white : Colors.green, fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    );
  }

  Widget _tabOperacao(String label, bool isCompraTab) {
    bool ativo = ehCompra == isCompraTab;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => ehCompra = isCompraTab),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ativo ? Colors.green : Colors.transparent, width: 3))),
          child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: ativo ? Colors.white : Colors.white38, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _cardInputCustom(String label) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.08), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: TextField(
                  controller: _inputController, 
                  keyboardType: TextInputType.number, 
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold), 
                  decoration: const InputDecoration(border: InputBorder.none), 
                  onChanged: (v) => setState(() {})
                )
              ),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: moedaSelecionada,
                  dropdownColor: const Color(0xFF142914),
                  icon: const Icon(Icons.arrow_drop_down, color: Colors.green),
                  style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 20),
                  items: listaMoedas.map((String moeda) => DropdownMenuItem<String>(value: moeda, child: Text(moeda))).toList(),
                  onChanged: (novoValor) {
                    setState(() => moedaSelecionada = novoValor!);
                    _fetchChartData(moedaSelecionada); 
                  }
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cardSaida(String label, String moeda, double valor) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.08), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(valor.toStringAsFixed(2), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              Text(moeda, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 20)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _info(String label, String val, {bool destaque = false, bool small = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: small ? Colors.white54 : Colors.white70, fontSize: small ? 12 : 14)),
          Text(val, style: TextStyle(color: destaque ? Colors.green : (small ? Colors.white54 : Colors.white), fontWeight: destaque ? FontWeight.bold : FontWeight.normal, fontSize: small ? 12 : 14)),
        ],
      ),
    );
  }

  Widget _buildGavetaAlertas() {
    return Drawer(
      backgroundColor: const Color(0xFF0A1F0A),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(top: 60, bottom: 20, left: 20),
            width: double.infinity,
            color: const Color(0xFF142914),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.settings, color: Colors.green, size: 40),
                SizedBox(height: 10),
                Text("Configurações", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // AQUI ESTÁ O BOTÃO DA BIOMETRIA PARA LIGAR/DESLIGAR
                SwitchListTile(
                  title: const Text("Acesso com Biometria", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: const Text("Usar impressão digital ou Face ID para entrar", style: TextStyle(color: Colors.white54)),
                  activeColor: Colors.green,
                  value: _biometriaAtivada,
                  onChanged: (val) async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('biometria_ativada', val);
                    setState(() => _biometriaAtivada = val);
                  },
                ),
                const Divider(color: Colors.white24, height: 30),
                
                const Text("Alvo de Preço (R\$):", style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 10),
                TextField(
                  controller: _alertaController, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Ex: 5.00", hintStyle: const TextStyle(color: Colors.white24),
                    filled: true, fillColor: Colors.white.withOpacity(0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 20),
SizedBox(
  width: double.infinity, height: 50,
  child: ElevatedButton(
    style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    onPressed: () async {
      // 1. Fecha a gaveta imediatamente para dar feedback visual
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("A guardar alerta no servidor..."), backgroundColor: Colors.orange));
      
      try {
        // 2. Obtém o Token único do aparelho para enviar o Push
        String? token = await FirebaseMessaging.instance.getToken();
        User? user = FirebaseAuth.instance.currentUser;
        
        if (user != null && token != null) {
          double? alvoValor = double.tryParse(_alertaController.text.replaceAll(',', '.'));
          
          // 3. Grava as configurações no Firestore
          await FirebaseFirestore.instance.collection('alertas_mercado').doc(user.uid).set({
            'email': user.email,
            'token_fcm': token,
            'moeda': moedaSelecionada,
            'alvo_preco': alvoValor ?? 0.0,
            'ativo': alertaAtivo,
            'data_atualizacao': FieldValue.serverTimestamp(),
          });
          
          if (mounted) {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Alerta ativado com sucesso!"), backgroundColor: Colors.green));
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Erro ao guardar alerta."), backgroundColor: Colors.red));
        }
      }
    },
    child: const Text("SALVAR ALERTA", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
  ),
)
              ],
            ),
          )
        ],
      ),
    );
  }
}