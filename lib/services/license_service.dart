import 'dart:async';
// Archivo: C:\AScafe-vibola\lib\services\license_service.dart
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'database_service.dart';

class LicenseService {
  static final LicenseService instance = LicenseService._init();
  LicenseService._init();

  static const String _alfabetoSeguro = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static const int bitContaduria = 1;
  static const int bitInformesAvanzados = 2;
  static const int bitRetirosCaja = 4;
  static const int bitAuditoria = 8;

  static const _secretosCompatibles = [
    'AvroraSoft_AScafe_Key_2026_Secure',
    'AvroraSoft_VibolaLLC_MasterKey_2026',
    'AvroraSoft_Master_Key_2026',
    'ASserial_AvroraSoft_2026',
  ];

  Future<String> _leerMachineGuidRegistroWindows() async {
    try {
      if (!Platform.isWindows) return '';
      final result = await Process.run(
        'reg',
        [
          'query',
          r'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Cryptography',
          '/v',
          'MachineGuid',
        ],
        runInShell: true,
      );
      if (result.exitCode == 0) {
        final salida = result.stdout.toString();
        final match = RegExp(
          r'MachineGuid\s+REG_SZ\s+([A-Fa-f0-9\-{}]+)',
          caseSensitive: false,
        ).firstMatch(salida);
        if (match != null) {
          return match.group(1)!.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();
        }
      }
    } catch (_) {}
    return '';
  }

  Future obtenerUIDPlacaBase() async {
    try {
      if (Platform.isWindows) {
        final regGuid = await _leerMachineGuidRegistroWindows();
        if (regGuid.isNotEmpty) {
          return regGuid;
        }
        final deviceInfo = DeviceInfoPlugin();
        final windowsInfo = await deviceInfo.windowsInfo;
        final idLimpio = windowsInfo.deviceId
            .replaceAll(RegExp(r'[{}]'), '')
            .trim()
            .toUpperCase();
        if (idLimpio.isNotEmpty) {
          return idLimpio;
        }
      }
      return 'WINDOWS-DEFAULT-UID';
    } catch (_) {
      return '56C58ECF-C4D6-4343-8FB3-CDF1327A1C8F';
    }
  }

  String _normalizarCodigoApp(String raw) {
    final limpio = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (limpio.isEmpty) return 'APPX0';
    if (limpio.length >= 5) return limpio.substring(0, 5);
    return limpio.padRight(5, 'X');
  }

  bool esSerialUniversal25ValidoFormato(String texto) {
    final limpio = texto.trim().toUpperCase();
    return RegExp(r'^[A-Z0-9]{5}(-[A-Z0-9]{5}){4}$').hasMatch(limpio);
  }

  Map<String, dynamic>? decodificarSerialUniversal25(String serial) {
    final limpio = serial.trim().toUpperCase();
    if (!esSerialUniversal25ValidoFormato(limpio)) return null;

    final partes = limpio.split('-');
    if (partes.length != 5) return null;

    final secApp = partes[0];
    final secDur = partes[1];
    final secMod = partes[2];
    final sec4 = partes[3];
    final sec5 = partes[4];

    bool esPerpetua = false;
    int meses = 0;

    if (secDur == 'PERPX') {
      esPerpetua = true;
      meses = 0;
    } else {
      final matchMeses = RegExp(r'^M(\d{2})(?:MX|XX)$').firstMatch(secDur);
      if (matchMeses == null) return null;
      meses = int.tryParse(matchMeses.group(1)!) ?? 0;
      if (meses <= 0) return null;
    }

    int mask = 0;
    bool cont = false;
    bool inf = false;
    bool ret = false;
    bool aud = false;

    final matchMd = RegExp(r'^MD(\d{2})X$').firstMatch(secMod);
    if (matchMd != null) {
      mask = (int.tryParse(matchMd.group(1)!) ?? 0) & 0xFF;
      cont = (mask & bitContaduria) != 0;
      inf = (mask & bitInformesAvanzados) != 0;
      ret = (mask & bitRetirosCaja) != 0;
      aud = (mask & bitAuditoria) != 0;
    } else {
      if (secMod.length != 5 || secMod[4] != 'X') return null;
      if ((secMod[0] != 'C' && secMod[0] != '0') ||
          (secMod[1] != 'I' && secMod[1] != '0') ||
          (secMod[2] != 'R' && secMod[2] != '0') ||
          (secMod[3] != 'A' && secMod[3] != '0')) {
        return null;
      }

      cont = secMod[0] == 'C';
      inf = secMod[1] == 'I';
      ret = secMod[2] == 'R';
      aud = secMod[3] == 'A';

      if (cont) mask |= bitContaduria;
      if (inf) mask |= bitInformesAvanzados;
      if (ret) mask |= bitRetirosCaja;
      if (aud) mask |= bitAuditoria;
    }

    return {
      'codigo_app': secApp,
      'meses': meses,
      'es_perpetua': esPerpetua,
      'mascara_modulos': mask,
      'modulo_contaduria': cont,
      'informes_avanzados': inf,
      'retiros_caja': ret,
      'auditoria': aud,
      'sec_app': secApp,
      'sec_duracion': secDur,
      'sec_modulos': secMod,
      'sec_4': sec4,
      'sec_5': sec5,
    };
  }

  String _calcularFirma5(String payload, String secreto) {
    final hmac = Hmac(sha256, utf8.encode(secreto));
    final digest = hmac.convert(utf8.encode(payload)).bytes;

    final firmaChars = StringBuffer();
    int acc = 0;
    int bits = 0;
    for (final b in digest) {
      acc = (acc << 8) | (b & 0xFF);
      bits += 8;
      while (bits >= 5) {
        bits -= 5;
        firmaChars.write(_alfabetoSeguro[(acc >> bits) & 0x1F]);
        if (firmaChars.length == 5) return firmaChars.toString();
      }
    }
    while (firmaChars.length < 5) {
      firmaChars.write(_alfabetoSeguro[0]);
    }
    return firmaChars.toString();
  }

  bool validarSerialUniversal25({
    required String serial,
    required String cliente,
    required String uidActual,
    String appNombre = 'AScafe',
    String codigoAppEsperado = 'CAFEX',
  }) {
    final info = decodificarSerialUniversal25(serial);
    if (info == null) return false;

    final partes = serial.trim().toUpperCase().split('-');
    if (partes.length != 5) return false;

    final sec1 = partes[0];
    final sec2 = partes[1];
    final sec3 = partes[2];
    final sec4Prov = partes[3];
    final sec5Prov = partes[4];

    final uidNorm = uidActual.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();
    final clienteTrim = cliente.trim();
    if (clienteTrim.isEmpty || uidNorm.isEmpty) return false;

    final int meses = info['meses'] as int;
    final bool perpetua = info['es_perpetua'] as bool;
    final int mask = info['mascara_modulos'] as int;
    final vigenciaTag =
        (perpetua || meses <= 0) ? 'PERPETUA' : 'MESES_${meses.clamp(1, 99)}';
    final maskCod = mask & 0xFF;

    final appCandidates = <String>{
      sec1,
      _normalizarCodigoApp(codigoAppEsperado),
      codigoAppEsperado.trim().toUpperCase(),
    }.toList();

    final clientesCandidatos = <String>{
      clienteTrim,
      clienteTrim.toUpperCase(),
    }.toList();

    for (final secreto in _secretosCompatibles) {
      for (final appPart in appCandidates) {
        for (final cliPart in clientesCandidatos) {
          final payloadConNonce =
              '$appPart|$appNombre|$cliPart|$uidNorm|$vigenciaTag|MOD_$maskCod|$sec2|$sec3|$sec5Prov';
          if (_calcularFirma5(payloadConNonce, secreto) == sec4Prov) {
            return true;
          }

          final payloadSinNonce =
              '$appPart|$appNombre|$cliPart|$uidNorm|$vigenciaTag|MOD_$maskCod|$sec2|$sec3';
          final hmac = Hmac(sha256, utf8.encode(secreto));
          final digest = hmac.convert(utf8.encode(payloadSinNonce)).bytes;
          final chars10 = StringBuffer();
          int acc = 0;
          int bits = 0;
          for (final b in digest) {
            acc = (acc << 8) | (b & 0xFF);
            bits += 8;
            while (bits >= 5) {
              bits -= 5;
              chars10.write(_alfabetoSeguro[(acc >> bits) & 0x1F]);
              if (chars10.length == 10) break;
            }
            if (chars10.length == 10) break;
          }
          final f10 = chars10.toString();
          if (f10.length == 10 &&
              f10.substring(0, 5) == sec4Prov &&
              f10.substring(5, 10) == sec5Prov) {
            return true;
          }
        }
      }
    }

    return false;
  }

  bool validarLicenciaArchivo(
    String contenidoLicencia,
    String uidActual, {
    String clienteOpcional = '',
  }) {
    final limpio = contenidoLicencia.trim().toUpperCase();
    if (esSerialUniversal25ValidoFormato(limpio)) {
      if (clienteOpcional.trim().isEmpty) return false;
      return validarSerialUniversal25(
        serial: limpio,
        cliente: clienteOpcional.trim(),
        uidActual: uidActual,
        appNombre: 'AScafe',
        codigoAppEsperado: 'CAFEX',
      );
    }

    try {
      final mapa = _decodificarContenidoLicencia(contenidoLicencia);
      if (mapa == null) return false;

      final cliente = (mapa['cliente'] ?? mapa['cliente_negocio'] ?? mapa['negocio'] ?? '').toString().trim();
      final uidLicenciaRaw = (mapa['uid'] ?? mapa['hardware_uid'] ?? mapa['id_hardware'] ?? '').toString().trim();
      final expiracion = (mapa['expiracion'] ?? mapa['fecha_expiracion'] ?? mapa['vencimiento'] ?? '').toString().trim();
      final firmaIngresada = (mapa['firma'] ?? mapa['signature'] ?? mapa['hash'] ?? '').toString().trim().toUpperCase();

      if (cliente.isEmpty || uidLicenciaRaw.isEmpty || expiracion.isEmpty || firmaIngresada.isEmpty) {
        return false;
      }

      final uidNorm = uidLicenciaRaw.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();
      final actualNorm = uidActual.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();

      if (uidNorm != 'CUALQUIER_PC' && uidNorm != actualNorm) {
        return false;
      }

      if (!expiracion.toUpperCase().contains('PERPETUA')) {
        final fechaExp = _parsearFechaSegura(expiracion);
        if (fechaExp != null) {
          final limiteExp = DateTime(fechaExp.year, fechaExp.month, fechaExp.day, 23, 59, 59);
          if (DateTime.now().isAfter(limiteExp)) {
            return false;
          }
        }
      }

      final bool tieneContaduria = licenciaIncluyeContaduria(contenidoLicencia);
      final variantesUid = <String>[uidLicenciaRaw, uidNorm];

      for (final secreto in _secretosCompatibles) {
        for (final u in variantesUid) {
          final firmaConMod = generarFirmaConModulos(
            cliente: cliente,
            uid: u,
            expiracion: expiracion,
            moduloContaduria: tieneContaduria,
            secreto: secreto,
          );
          if (firmaConMod == firmaIngresada) return true;

          final firmaClasica = generarFirma(
            cliente: cliente,
            uid: u,
            expiracion: expiracion,
            secreto: secreto,
          );
          if (firmaClasica == firmaIngresada) return true;
        }
      }

      return false;
    } catch (_) {
      return false;
    }
  }

  String generarFirma({
    required String cliente,
    required String uid,
    required String expiracion,
    String secreto = 'AvroraSoft_AScafe_Key_2026_Secure',
  }) {
    final payload = '$cliente|$uid|$expiracion';
    final hmac = Hmac(sha256, utf8.encode(secreto));
    return hmac.convert(utf8.encode(payload)).toString().toUpperCase();
  }

  String generarFirmaConModulos({
    required String cliente,
    required String uid,
    required String expiracion,
    required bool moduloContaduria,
    String secreto = 'AvroraSoft_AScafe_Key_2026_Secure',
  }) {
    final flagCont = moduloContaduria ? 'CONT_1' : 'CONT_0';
    final payload = '$cliente|$uid|$expiracion|$flagCont';
    final hmac = Hmac(sha256, utf8.encode(secreto));
    return hmac.convert(utf8.encode(payload)).toString().toUpperCase();
  }

  Map<String, dynamic>? _decodificarContenidoLicencia(String contenidoRaw) {
    String texto = contenidoRaw.replaceAll('\uFEFF', '').trim();
    if (texto.isEmpty) return null;

    if (texto.toUpperCase().startsWith('AVS1:')) {
      texto = texto.substring(5).trim();
    } else if (texto.toUpperCase().startsWith('ASCAFE:')) {
      texto = texto.substring(7).trim();
    }

    try {
      final dec = jsonDecode(texto);
      if (dec is Map) return Map<String, dynamic>.from(dec);
    } catch (_) {
      try {
        final normalizado = base64.normalize(
          texto.replaceAll('-', '+').replaceAll('_', '/').replaceAll(RegExp(r'\s+'), ''),
        );
        final decoded = utf8.decode(base64Decode(normalizado)).replaceAll('\uFEFF', '').trim();
        final dec2 = jsonDecode(decoded);
        if (dec2 is Map) return Map<String, dynamic>.from(dec2);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  DateTime? _parsearFechaSegura(String textoFecha) {
    final limpio = textoFecha.trim();
    final iso = DateTime.tryParse(limpio);
    if (iso != null) return iso;

    if (limpio.contains('/')) {
      final partes = limpio.split('/');
      if (partes.length == 3) {
        final dia = int.tryParse(partes[0]);
        final mes = int.tryParse(partes[1]);
        final anio = int.tryParse(partes[2]);
        if (dia != null && mes != null && anio != null) {
          return DateTime(anio, mes, dia, 23, 59, 59);
        }
      }
    }
    return null;
  }

  bool licenciaIncluyeContaduria(String contenidoJson) {
    try {
      final infoUniversal = decodificarSerialUniversal25(contenidoJson);
      if (infoUniversal != null) {
        return infoUniversal['modulo_contaduria'] == true;
      }
      final mapa = _decodificarContenidoLicencia(contenidoJson);
      if (mapa == null) return false;
      final val = mapa['modulo_contaduria'] ?? mapa['contaduria'] ?? mapa['incluye_contaduria'];
      if (val == null) return false;
      return val == true || val.toString().toLowerCase() == 'true' || val.toString() == '1';
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic>? obtenerDetallesLicencia(String contenidoJson) {
    final infoUniversal = decodificarSerialUniversal25(contenidoJson);
    if (infoUniversal != null) return infoUniversal;
    return _decodificarContenidoLicencia(contenidoJson);
  }

  int calcularDiasRestantes(String expiracionIso) {
    try {
      if (expiracionIso.isEmpty) return 99999;
      if (expiracionIso.toUpperCase().contains('PERPETUA')) return 99999;
      final fechaExp = _parsearFechaSegura(expiracionIso);
      if (fechaExp == null) return 99999;
      return fechaExp.difference(DateTime.now()).inDays;
    } catch (_) {
      return 0;
    }
  }

  Future<DateTime> obtenerFechaActivacionPersistida(String serial, {bool inicializarSiFalta = false}) async {
    final limpio = serial.trim().toUpperCase();
    final cfg = await DatabaseService.instance.obtenerConfiguracionNegocio();
    final serialGuardado = (cfg['serial_activacion_serial'] ?? cfg['serial_activacion'] ?? '').toString().trim().toUpperCase();
    final fechaRaw = (cfg['serial_activacion_fecha'] ?? '').toString().trim();
    final parsed = DateTime.tryParse(fechaRaw);

    if (serialGuardado == limpio && parsed != null) {
      return parsed;
    }

    final ahora = DateTime.now();
    if (inicializarSiFalta && limpio.isNotEmpty) {
      await DatabaseService.instance.guardarConfiguracionNegocio({
        'serial_activacion_serial': limpio,
        'serial_activacion_fecha': ahora.toIso8601String(),
      });
    }
    return ahora;
  }

  DateTime calcularFechaExpiracion({
    required DateTime activadoEn,
    required int meses,
    required bool esPerpetua,
  }) {
    if (esPerpetua) {
      return DateTime(activadoEn.year + 100, activadoEn.month, activadoEn.day, activadoEn.hour, activadoEn.minute, activadoEn.second);
    }
    final safeMeses = meses <= 0 ? 1 : meses;
    final totalMeses = (activadoEn.month - 1) + safeMeses;
    final targetYear = activadoEn.year + (totalMeses ~/ 12);
    final targetMonth = (totalMeses % 12) + 1;
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final safeDay = activadoEn.day > lastDayOfTargetMonth ? lastDayOfTargetMonth : activadoEn.day;
    return DateTime(
      targetYear,
      targetMonth,
      safeDay,
      activadoEn.hour,
      activadoEn.minute,
      activadoEn.second,
    );
  }

  Future activarYGuardarSerial({
    required String serial,
    required String cliente,
  }) async {
    final serialLimpio = serial.trim().toUpperCase();
    final clienteLimpio = cliente.trim();
    final uidActual = (await obtenerUIDPlacaBase()).toString();

    if (!esSerialUniversal25ValidoFormato(serialLimpio)) {
      return {
        'ok': false,
        'motivo': 'Use el formato de 25 caracteres en 5 secciones (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX).',
      };
    }

    final info = decodificarSerialUniversal25(serialLimpio);
    if (info == null) {
      return {
        'ok': false,
        'motivo': 'No se pudo decodificar la duracion o modulos del serial.',
      };
    }

    final valido = validarSerialUniversal25(
      serial: serialLimpio,
      cliente: clienteLimpio,
      uidActual: uidActual,
      appNombre: 'AScafe',
      codigoAppEsperado: 'CAFEX',
    );
    if (!valido) {
      return {
        'ok': false,
        'motivo': 'Serial invalido para este cliente o UID ($uidActual).',
      };
    }

    final bool incluyeCont = info['modulo_contaduria'] == true;
    final fechaActivacion = await obtenerFechaActivacionPersistida(serialLimpio, inicializarSiFalta: true);
    final int meses = (info['meses'] as int?) ?? 0;
    final bool esPerp = info['es_perpetua'] == true;
    final expiraEn = calcularFechaExpiracion(
      activadoEn: fechaActivacion,
      meses: meses,
      esPerpetua: esPerp,
    );
    if (!esPerp && DateTime.now().isAfter(expiraEn)) {
      return {
        'ok': false,
        'motivo': 'La vigencia del serial ya expiro ().',
      };
    }

    await DatabaseService.instance.guardarConfiguracionNegocio({
      'serial_activacion': serialLimpio,
      'serial_activacion_serial': serialLimpio,
      'serial_activacion_fecha': fechaActivacion.toIso8601String(),
      'nombre_negocio': clienteLimpio,
      'modulo_contaduria_activo': incluyeCont ? 'true' : 'false',
    });

    return {
      'ok': true,
      'serial': serialLimpio,
      'cliente': clienteLimpio,
      'uid': uidActual,
      'meses': info['meses'],
      'es_perpetua': info['es_perpetua'],
      'modulo_contaduria': incluyeCont,
      'informes_avanzados': info['informes_avanzados'],
      'retiros_caja': info['retiros_caja'],
      'auditoria': info['auditoria'],
    };
  }
}


