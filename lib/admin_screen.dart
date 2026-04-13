import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _deliveryController = TextEditingController();
  final _novaMoedaController = TextEditingController();
  bool _isLoading = false;

  // Controlo de Horários
  String statusLoja = 'auto';
  TimeOfDay hrAbertura = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay hrFechamento = const TimeOfDay(hour: 18, minute: 0);
  List<String> diasFunc = ['1', '2', '3', '4', '5']; // 1=Seg, 0=Dom

  // Moedas Dinâmicas
  List<String> moedas = ['USD', 'EUR', 'GBP', 'CAD', 'CHF', 'AUD', 'JPY', 'MXN', 'CLP', 'NZD'];
  Map<String, Map<String, TextEditingController>> _controllers = {};

  @override
  void initState() {
    super.initState();
    _inicializarControladores();
    _carregarDados();
  }

  void _inicializarControladores() {
    for (var m in moedas) {
      if (!_controllers.containsKey(m)) {
        _controllers[m] = {
          'venda_especie': TextEditingController(text: '0.0045'),
          'compra_especie': TextEditingController(text: '0.0050'),
          'venda_cartao': TextEditingController(text: '0.0117'),
          'compra_cartao': TextEditingController(text: '0.0389'),
          'venda_remessa': TextEditingController(text: '0.012'),
          'compra_remessa': TextEditingController(text: '0.012'),
        };
      }
    }
  }

  Future<void> _carregarDados() async {
    final doc = await FirebaseFirestore.instance.collection('config').doc('taxas_v2').get();
    if (doc.exists) {
      final data = doc.data()!;
      setState(() {
        _deliveryController.text = (data['delivery'] ?? 30.00).toString();
        statusLoja = data['status_loja'] ?? 'auto';
        
        if (data['hr_abertura'] != null) {
          final parts = data['hr_abertura'].toString().split(':');
          hrAbertura = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
        }
        if (data['hr_fechamento'] != null) {
          final parts = data['hr_fechamento'].toString().split(':');
          hrFechamento = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
        }
        if (data['dias_func'] != null) {
          diasFunc = List<String>.from(data['dias_func']);
        }

        if (data['spreads'] != null) {
          Map<String, dynamic> spreadsDB = data['spreads'];
          moedas = spreadsDB.keys.toList(); // Atualiza a lista com o que vem do banco
          _inicializarControladores(); // Garante controladores para as novas moedas

          for (var m in moedas) {
            _controllers[m]!['venda_especie']?.text = (spreadsDB[m]['venda_especie'] ?? 0.0045).toString();
            _controllers[m]!['compra_especie']?.text = (spreadsDB[m]['compra_especie'] ?? 0.0050).toString();
            _controllers[m]!['venda_cartao']?.text = (spreadsDB[m]['venda_cartao'] ?? 0.0117).toString();
            _controllers[m]!['compra_cartao']?.text = (spreadsDB[m]['compra_cartao'] ?? 0.0389).toString();
            _controllers[m]!['venda_remessa']?.text = (spreadsDB[m]['venda_remessa'] ?? 0.012).toString();
            _controllers[m]!['compra_remessa']?.text = (spreadsDB[m]['compra_remessa'] ?? 0.012).toString();
          }
        }
      });
    }
  }

  Future<void> _salvarConfiguracoes() async {
    setState(() => _isLoading = true);
    
    Map<String, dynamic> spreadsData = {};
    for (var m in moedas) {
      spreadsData[m] = {
        'venda_especie': double.tryParse(_controllers[m]!['venda_especie']!.text) ?? 0.0045,
        'compra_especie': double.tryParse(_controllers[m]!['compra_especie']!.text) ?? 0.0050,
        'venda_cartao': double.tryParse(_controllers[m]!['venda_cartao']!.text) ?? 0.0117,
        'compra_cartao': double.tryParse(_controllers[m]!['compra_cartao']!.text) ?? 0.0389,
        'venda_remessa': double.tryParse(_controllers[m]!['venda_remessa']!.text) ?? 0.012,
        'compra_remessa': double.tryParse(_controllers[m]!['compra_remessa']!.text) ?? 0.012,
      };
    }

    String hrAbStr = "${hrAbertura.hour.toString().padLeft(2,'0')}:${hrAbertura.minute.toString().padLeft(2,'0')}";
    String hrFcStr = "${hrFechamento.hour.toString().padLeft(2,'0')}:${hrFechamento.minute.toString().padLeft(2,'0')}";

    await FirebaseFirestore.instance.collection('config').doc('taxas_v2').set({
      'delivery': double.tryParse(_deliveryController.text) ?? 30.0,
      'status_loja': statusLoja,
      'hr_abertura': hrAbStr,
      'hr_fechamento': hrFcStr,
      'dias_func': diasFunc,
      'spreads': spreadsData,
      'ultima_atualizacao': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    
    setState(() => _isLoading = false);
    if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Configurações atualizadas!"), backgroundColor: Colors.green));
  }

  void _adicionarMoeda() {
    String novaMoeda = _novaMoedaController.text.trim().toUpperCase();
    if (novaMoeda.length == 3 && !moedas.contains(novaMoeda)) {
      setState(() {
        moedas.add(novaMoeda);
        _inicializarControladores();
        _novaMoedaController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$novaMoeda adicionada. Guarde para efetivar!"), backgroundColor: Colors.green));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Código inválido ou já existe (Ex: ARS)"), backgroundColor: Colors.red));
    }
  }

  Future<void> _selecionarHora(bool isAbertura) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: isAbertura ? hrAbertura : hrFechamento,
    );
    if (picked != null) {
      setState(() {
        if (isAbertura) hrAbertura = picked;
        else hrFechamento = picked;
      });
    }
  }

  Widget _buildDiaCheckbox(String label, String value) {
    bool isSelected = diasFunc.contains(value);
    return FilterChip(
      label: Text(label, style: TextStyle(color: isSelected ? Colors.white : Colors.white70)),
      selected: isSelected,
      selectedColor: Colors.green,
      backgroundColor: Colors.white.withOpacity(0.1),
      onSelected: (bool selected) {
        setState(() {
          if (selected) diasFunc.add(value);
          else diasFunc.remove(value);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1F0A),
      appBar: AppBar(
        title: const Text("Painel Vip's", style: TextStyle(color: Colors.white, fontSize: 18)), 
        backgroundColor: const Color(0xFF142914), centerTitle: true, iconTheme: const IconThemeData(color: Colors.green),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. HORÁRIOS DE FUNCIONAMENTO
                  const Text("1. Horários e Funcionamento", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(15)),
                    child: Column(
                      children: [
                        DropdownButtonFormField<String>(
                          value: statusLoja,
                          dropdownColor: const Color(0xFF142914),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: "Status da Loja", labelStyle: TextStyle(color: Colors.green)),
                          items: const [
                            DropdownMenuItem(value: 'auto', child: Text("Automático (Segue horários)")),
                            DropdownMenuItem(value: 'aberta', child: Text("Sempre Aberta (Forçar)")),
                            DropdownMenuItem(value: 'fechada', child: Text("Sempre Fechada (Forçar)")),
                          ],
                          onChanged: (val) => setState(() => statusLoja = val!),
                        ),
                        const SizedBox(height: 15),
                        Row(
                          children: [
                            Expanded(child: OutlinedButton(onPressed: () => _selecionarHora(true), child: Text("Abre: ${hrAbertura.format(context)}", style: const TextStyle(color: Colors.white)))),
                            const SizedBox(width: 10),
                            Expanded(child: OutlinedButton(onPressed: () => _selecionarHora(false), child: Text("Fecha: ${hrFechamento.format(context)}", style: const TextStyle(color: Colors.white)))),
                          ],
                        ),
                        const SizedBox(height: 15),
                        Wrap(
                          spacing: 8.0,
                          children: [
                            _buildDiaCheckbox("Seg", "1"), _buildDiaCheckbox("Ter", "2"), _buildDiaCheckbox("Qua", "3"),
                            _buildDiaCheckbox("Qui", "4"), _buildDiaCheckbox("Sex", "5"), _buildDiaCheckbox("Sáb", "6"), _buildDiaCheckbox("Dom", "0"),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),

                  // 2. DELIVERY
                  const Text("2. Taxa de Delivery Global", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  TextField(
                    controller: _deliveryController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "Valor Padrão (R\$)", labelStyle: const TextStyle(color: Colors.white70),
                      filled: true, fillColor: Colors.white.withOpacity(0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 30),

                  // 3. MOEDAS E SPREADS
                  const Text("3. Spreads e Novas Moedas", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _novaMoedaController,
                          maxLength: 3,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: "Código (Ex: ARS)", counterText: "",
                            filled: true, fillColor: Colors.white.withOpacity(0.05),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20)),
                        onPressed: _adicionarMoeda,
                        child: const Text("Adicionar", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      )
                    ],
                  ),
                  const SizedBox(height: 15),
                  
                  // Lista de Moedas (Acordeão)
                  ...moedas.map((m) {
                    return Card(
                      color: Colors.white.withOpacity(0.05),
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ExpansionTile(
                        title: Text("Spreads: $m", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                        iconColor: Colors.green, collapsedIconColor: Colors.white54,
                        children: [
                          _gridField("Venda Espécie", _controllers[m]!['venda_especie']!),
                          _gridField("Compra Espécie", _controllers[m]!['compra_especie']!),
                          _gridField("Venda Cartão", _controllers[m]!['venda_cartao']!),
                          _gridField("Compra Cartão", _controllers[m]!['compra_cartao']!),
                          _gridField("Venda Remessa", _controllers[m]!['venda_remessa']!),
                          _gridField("Compra Remessa", _controllers[m]!['compra_remessa']!),
                          const SizedBox(height: 10),
                        ],
                      ),
                    );
                  }).toList(),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity, height: 60,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                onPressed: _isLoading ? null : _salvarConfiguracoes,
                child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("SALVAR TUDO", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16)),
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget _gridField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70)),
          SizedBox(
            width: 100,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white, fontSize: 14),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                filled: true, fillColor: Colors.white.withOpacity(0.1),
                contentPadding: const EdgeInsets.symmetric(vertical: 5),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
          )
        ],
      ),
    );
  }
}