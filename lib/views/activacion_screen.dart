// Nombre del archivo: views/activacion_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/license_service.dart';
import '../services/database_service.dart';

class ActivacionScreen extends StatefulWidget {
  final VoidCallback onLicenciaAceptada;

  const ActivacionScreen({super.key, required this.onLicenciaAceptada});

  @override
  State<ActivacionScreen> createState() => _ActivacionScreenState();
}

class _ActivacionScreenState extends State<ActivacionScreen> {
  String _uidHardware = 'Leyendo hardware...';
  bool _cargando = true;
  bool _activando = false;

  final TextEditingController _clienteCtrl = TextEditingController();
  final TextEditingController _serialCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargarUIDYDatos();
  }

  @override
  void dispose() {
    _clienteCtrl.dispose();
    _serialCtrl.dispose();
    super.dispose();
  }

  Future _cargarUIDYDatos() async {
    final uid = (await LicenseService.instance.obtenerUIDPlacaBase()).toString();
    String clienteGuardado = '';
    String serialGuardado = '';
    try {
      final cfg = await DatabaseService.instance.obtenerConfiguracionNegocio();
      clienteGuardado = (cfg['nombre_negocio'] ?? '').toString().trim();
      serialGuardado = (cfg['serial_activacion'] ?? '').toString().trim();
      if (clienteGuardado.toLowerCase() == 'ascafe') {
        clienteGuardado = '';
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _uidHardware = uid;
      if (_clienteCtrl.text.trim().isEmpty && clienteGuardado.isNotEmpty) {
        _clienteCtrl.text = clienteGuardado;
      }
      if (_serialCtrl.text.trim().isEmpty &&
          LicenseService.instance.esSerialUniversal25ValidoFormato(serialGuardado)) {
        _serialCtrl.text = serialGuardado;
      }
      _cargando = false;
    });
  }

  Future _enviarWhatsApp() async {
    const String telefonoEmpresa = '59173995224';
    final mensaje = Uri.encodeComponent(
      'Hola, necesito activar el sistema AScafe para mi PC.\nMi UID de placa base es: *$_uidHardware*',
    );

    final Uri url = Uri.parse('https://wa.me/$telefonoEmpresa?text=$mensaje');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future _pegarSerial() async {
    final data = await Clipboard.getData('text/plain');
    final raw = (data?.text ?? '').trim().toUpperCase();
    if (raw.isEmpty) return;

    final match25 = RegExp(r'[A-Z0-9]{5}(?:-[A-Z0-9]{5}){4}').firstMatch(raw);
    final serialExtraido = match25 != null ? match25.group(0)! : raw;

    if (!mounted) return;
    setState(() {
      _serialCtrl.text = serialExtraido;
    });
  }

  Future _activarSerial25() async {
    final cliente = _clienteCtrl.text.trim();
    final serial = _serialCtrl.text.trim().toUpperCase();

    if (cliente.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Ingrese el nombre del cliente o establecimiento.'),
        ),
      );
      return;
    }

    if (!LicenseService.instance.esSerialUniversal25ValidoFormato(serial)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Ingrese un serial de 25 caracteres (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX).'),
        ),
      );
      return;
    }

    setState(() => _activando = true);
    try {
      final res = await LicenseService.instance.activarYGuardarSerial(
        serial: serial,
        cliente: cliente,
      );

      if (!mounted) return;
      if (res is Map && res['ok'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.green,
            content: Text('Licencia activada con exito.'),
          ),
        );
        widget.onLicenciaAceptada();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text((res is Map ? res['motivo'] : null)?.toString() ?? 'Serial no valido.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Error al activar el serial: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _activando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final infoLeida = LicenseService.instance.decodificarSerialUniversal25(_serialCtrl.text);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0F1D),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Container(
            width: 480,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1626),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFFAB00), width: 1.5),
            ),
            child: _cargando
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFAB00)))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Text(
                        'Activacion de Licencia AScafe',
                        style: TextStyle(
                          color: Color(0xFFFFAB00),
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Copie su UID o envielo por WhatsApp y pegue su serial de 25 caracteres.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                      const SizedBox(height: 18),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'UID de la Placa Base (Hardware ID):',
                          style: TextStyle(
                            color: Color(0xFF00E5FF),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF131C31),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _uidHardware,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  letterSpacing: 1.1,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy, color: Color(0xFFFFAB00), size: 20),
                              tooltip: 'Copiar UID',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _uidHardware));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('UID copiado al portapapeles')),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 42),
                        ),
                        onPressed: _enviarWhatsApp,
                        icon: const Icon(Icons.chat, size: 18),
                        label: const Text(
                          'Enviar UID por WhatsApp',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const Divider(color: Colors.white24, height: 24),
                      TextField(
                        controller: _clienteCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          labelText: 'Cliente / Establecimiento',
                          filled: true,
                          fillColor: Color(0xFF131C31),
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.store, color: Color(0xFFFFAB00)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _serialCtrl,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          color: Color(0xFF00E5FF),
                          fontFamily: 'Consolas',
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Serial (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX)',
                          filled: true,
                          fillColor: const Color(0xFF131C31),
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.vpn_key, color: Color(0xFFFFAB00)),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.content_paste, color: Color(0xFFFFAB00)),
                            tooltip: 'Pegar serial',
                            onPressed: _pegarSerial,
                          ),
                        ),
                      ),
                      if (infoLeida != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          infoLeida['es_perpetua'] == true
                              ? 'Vigencia: PERPETUA  |  Modulos: ${infoLeida['sec_modulos']}'
                              : 'Vigencia: ${infoLeida['meses']} meses  |  Modulos: ${infoLeida['sec_modulos']}',
                          style: const TextStyle(
                            color: Color(0xFF00E676),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black,
                          minimumSize: const Size(double.infinity, 48),
                        ),
                        onPressed: _activando ? null : _activarSerial25,
                        icon: const Icon(Icons.check_circle, size: 20),
                        label: Text(
                          _activando ? 'Validando Serial...' : 'Activar / Cambiar Serial',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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
