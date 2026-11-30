import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';

import '../services/app_data.dart';
import '../services/studytrack_repository.dart';

/// Registro de estudio conectado a la misma API que la meta del Dashboard.
class StudySessionScreen extends StatefulWidget {
  const StudySessionScreen({super.key, required this.repositorio});

  final StudyTrackRepository repositorio;

  @override
  State<StudySessionScreen> createState() => _StudySessionScreenState();
}

class _StudySessionScreenState extends State<StudySessionScreen>
    with WidgetsBindingObserver {
  static const Color bordo = Color(0xFF670810);
  final Stopwatch _reloj = Stopwatch();
  final TextEditingController _minutosController = TextEditingController();
  Timer? _actualizador;
  String _materiaId = '';
  bool _guardando = false;
  bool _salidaConfirmada = false;
  bool _cargando = true;
  String? _sesionId;
  DateTime? _fechaSesion;
  DateTime? _tramoDesde;
  int _segundosPrevios = 0;
  Future<void> _escrituras = Future<void>.value();
  final SharedPreferencesAsync _preferencias = SharedPreferencesAsync();
  String get _claveSesion => 'studytrack_sesion_pendiente_${widget.repositorio.uid}';

  int get _segundosActuales {
    final adicional = _tramoDesde == null
        ? 0 : DateTime.now().difference(_tramoDesde!).inSeconds.clamp(0, 86400);
    return (_segundosPrevios + adicional).clamp(0, 86400);
  }

  bool get _estaCorriendo => _tramoDesde != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recuperarSesion();
  }

  Future<void> _persistirSesion() {
    final contenido = _sesionId == null ? null : jsonEncode({
      'id': _sesionId,
      'fecha': _fechaSesion!.toUtc().toIso8601String(),
      'materiaId': _materiaId,
      'segundos': _segundosPrevios,
      'tramo': _tramoDesde?.toUtc().toIso8601String(),
    });
    _escrituras = _escrituras.catchError((Object _) {}).then((_) async {
      if (contenido == null) {
        await _preferencias.remove(_claveSesion);
      } else {
        await _preferencias.setString(_claveSesion, contenido);
      }
    });
    return _escrituras;
  }

  Future<void> _recuperarSesion() async {
    try {
      final guardado = await _preferencias.getString(_claveSesion);
      if (guardado != null) {
        final datos = jsonDecode(guardado) as Map<String, dynamic>;
        final tramo = datos['tramo'] == null
            ? null : DateTime.parse(datos['tramo'] as String);
        _sesionId = datos['id'] as String;
        _fechaSesion = DateTime.parse(datos['fecha'] as String);
        _materiaId = datos['materiaId'] as String? ?? '';
        _segundosPrevios = (datos['segundos'] as num).toInt().clamp(0, 86400);
        if (tramo != null) {
          _segundosPrevios = (_segundosPrevios +
              DateTime.now().difference(tramo).inSeconds.clamp(0, 86400))
              .clamp(0, 86400);
        }
        // Al reabrir, la sesión se recupera PAUSADA. El usuario confirma
        // si el tiempo transcurrido corresponde a tiempo real de estudio.
        _tramoDesde = null;
        await _persistirSesion();
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _dialogoRecuperacion(tramo != null);
          });
        }
      }
    } catch (_) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _mensaje(_t(
              'No se pudo recuperar la sesión anterior. Los datos no se borraron.',
              'Não foi possível recuperar a sessão anterior. Os dados não foram apagados.',
            ));
          }
        });
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _dialogoRecuperacion(bool estabaCorriendo) async {
    final conservar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(_t('Sesión recuperada', 'Sessão recuperada')),
        content: Text(estabaCorriendo
            ? _t('El tiempo incluye lo transcurrido mientras la app estuvo cerrada. Verificá si realmente estudiaste todo ese período. Si no, descartá y registrá los minutos reales manualmente.',
                'O tempo inclui o período em que o app esteve fechado. Confira antes de salvar; caso contrário descarte e registre manualmente.')
            : _t('Tu sesión quedó guardada en este dispositivo y está pausada.',
                'Sua sessão ficou salva neste dispositivo e está pausada.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('Descartar', 'Descartar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_t('Conservar', 'Manter')),
          ),
        ],
      ),
    );
    if (conservar == false && mounted) await _descartarSesion();
  }

  Future<void> _confirmarDescarte() async {
    if (_guardando) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('¿Descartar sesión?', 'Descartar sessão?')),
        content: Text(_t(
          'El tiempo que todavía no guardaste en la API se perderá.',
          'O tempo ainda não salvo na API será perdido.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('Cancelar', 'Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_t('Descartar', 'Descartar')),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) await _descartarSesion();
  }

  Future<void> _descartarSesion() async {
    _actualizador?.cancel();
    _reloj.stop();
    _reloj.reset();
    _tramoDesde = null;
    _segundosPrevios = 0;
    _sesionId = null;
    _fechaSesion = null;
    if (mounted) setState(() {});
    try {
      await _persistirSesion();
    } catch (_) {
      if (mounted) {
        _mensaje(_t('No se pudo borrar el borrador local.',
            'Não foi possível excluir o rascunho local.'));
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_sesionId != null) {
      _persistirSesion();
      if (state == AppLifecycleState.resumed && mounted) setState(() {});
    }
  }


  String _t(String es, String pt) =>
      Localizations.localeOf(context).languageCode == 'pt' ? pt : es;

  String get _tiempo {
    final total = _segundosActuales;
    final horas = (total ~/ 3600).toString().padLeft(2, '0');
    final minutos = ((total ~/ 60) % 60).toString().padLeft(2, '0');
    final segundos = (total % 60).toString().padLeft(2, '0');
    return '$horas:$minutos:$segundos';
  }

  Future<void> _iniciarPausar() async {
    if (_guardando || _cargando) return;
    if (_estaCorriendo) {
      _segundosPrevios = _segundosActuales;
      _tramoDesde = null;
      _actualizador?.cancel();
    } else {
      if (_segundosActuales >= 86400) {
        _mensaje(_t('Máximo 24 horas por sesión.', 'Máximo de 24 horas por sessão.'));
        return;
      }
      _sesionId ??= newAppId();
      _fechaSesion ??= DateTime.now();
      _tramoDesde = DateTime.now();
      _actualizador?.cancel();
      _actualizador = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_segundosActuales >= 86400) {
          _segundosPrevios = 86400;
          _tramoDesde = null;
          _actualizador?.cancel();
          _persistirSesion();
        }
        setState(() {});
      });
    }
    setState(() {});
    try {
      await _persistirSesion();
    } catch (_) {
      if (mounted) {
        _mensaje(_t('No se pudo proteger el cronómetro localmente.',
            'Não foi possível proteger o cronômetro localmente.'));
      }
    }
  }

  Future<void> _guardarSesion(int minutos, {required bool cronometro}) async {
    if (_guardando) return;
    if (cronometro && _estaCorriendo) {
      _segundosPrevios = _segundosActuales;
      _tramoDesde = null;
      _actualizador?.cancel();
    }
    if (minutos < 1 || minutos > 1440) {
      _mensaje(_t('Ingresá entre 1 y 1440 minutos.',
          'Informe de 1 a 1440 minutos.'));
      return;
    }
    setState(() => _guardando = true);
    try {
      if (cronometro) {
        await _persistirSesion();
        // ID fijo para que reintentos no creen registros duplicados.
        await widget.repositorio.sesionesEstudio.doc(_sesionId!).set({
          'materiaId': _materiaId,
          'minutos': minutos,
          'fecha': AppTimestamp.fromDate(_fechaSesion!),
        });
        await _descartarSesion();
      } else {
        await widget.repositorio.registrarEstudio(
          minutos: minutos, materiaId: _materiaId);
        _minutosController.clear();
      }
      if (mounted) _mensaje(_t('¡Sesión guardada!', 'Sessão salva!'));
    } catch (_) {
      if (mounted) {
        _mensaje(_t(
          'No se confirmó el guardado. La sesión del cronómetro se conserva; reintentá.',
          'Não foi possível confirmar. A sessão do cronômetro foi preservada; tente novamente.',
        ));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _mensaje(String mensaje) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _configurarMeta(int actual) async {
    int seleccion = actual;
    final nueva = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, cambiar) => AlertDialog(
          title: Text(_t('Meta de estudio', 'Meta de estudo')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_t('¿Cuántos días por semana querés estudiar?',
                  'Quantos dias por semana deseja estudar?')),
              const SizedBox(height: 12),
              DropdownButton<int>(
                value: seleccion,
                isExpanded: true,
                items: [
                  for (int dia = 1; dia <= 7; dia++)
                    DropdownMenuItem(value: dia, child: Text('$dia')),
                ],
                onChanged: (valor) {
                  if (valor != null) cambiar(() => seleccion = valor);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_t('Cancelar', 'Cancelar')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, seleccion),
              child: Text(_t('Guardar', 'Salvar')),
            ),
          ],
        ),
      ),
    );
    if (nueva == null || nueva == actual || !mounted) return;
    setState(() => _guardando = true);
    try {
      await widget.repositorio.actualizarMetaSemanal(nueva);
      if (mounted) _mensaje(_t('Meta actualizada.', 'Meta atualizada.'));
    } catch (_) {
      if (mounted) {
        _mensaje(_t('No se pudo actualizar la meta.',
            'Não foi possível atualizar a meta.'));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<bool> _confirmarSalida() async {
    if (_sesionId == null) return true;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(_t('¿Salir de la pantalla?', 'Sair da tela?')),
            content: Text(_t(
                'La sesión se guardará en este dispositivo para recuperarla después.',
                'A sessão ficará salva neste dispositivo para recuperação.')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_t('Continuar', 'Continuar')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(_t('Salir', 'Sair')),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actualizador?.cancel();
    _reloj.stop();
    _minutosController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esOscuro = tema.brightness == Brightness.dark;
    final acento = esOscuro ? const Color(0xFFE57373) : bordo;
    final textoSobreAcento = esOscuro ? Colors.black : Colors.white;
    return PopScope(
      canPop: _salidaConfirmada || _sesionId == null,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _confirmarSalida() && context.mounted) {
          if (_estaCorriendo) {
            _segundosPrevios = _segundosActuales;
            _tramoDesde = null;
            _actualizador?.cancel();
          }
          try {
            await _persistirSesion();
          } catch (_) {
            if (mounted) {
              _mensaje(_t('No se pudo proteger el borrador.',
                  'Não foi possível proteger o rascunho.'));
            }
            return;
          }
          if (!mounted) return;
          setState(() => _salidaConfirmada = true);
          Navigator.of(this.context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Sesiones de estudio', 'Sessões de estudo')),
          backgroundColor: bordo,
          foregroundColor: Colors.white,
        ),
        body: _cargando
            ? const Center(child: CircularProgressIndicator())
            : Theme(
                data: tema.copyWith(
                  filledButtonTheme: FilledButtonThemeData(
                    style: FilledButton.styleFrom(
                      backgroundColor: acento,
                      foregroundColor: textoSobreAcento,
                    ),
                  ),
                  outlinedButtonTheme: OutlinedButtonThemeData(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: acento,
                      side: BorderSide(color: acento),
                    ),
                  ),
                ),
                child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            StreamBuilder<AppQuerySnapshot>(
              stream: widget.repositorio.escucharMaterias,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(_t('No se pudieron cargar las materias.',
                      'Não foi possível carregar as disciplinas.'));
                }
                final materias = snapshot.data?.docs ?? [];
                final opciones = <DropdownMenuItem<String>>[
                  DropdownMenuItem(
                    value: '',
                    child: Text(_t('Sin materia específica', 'Sem disciplina específica')),
                  ),
                  ...materias.map((materia) => DropdownMenuItem(
                        value: materia.id,
                        child: Text(materia.data()['nombre']?.toString() ??
                            _t('Materia', 'Disciplina')),
                      )),
                ];
                final idValido = materias.any((m) => m.id == _materiaId)
                    ? _materiaId
                    : '';
                return DropdownButtonFormField<String>(
                  key: ValueKey(idValido),
                  initialValue: idValido,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _t('Materia (opcional)', 'Disciplina (opcional)'),
                    border: const OutlineInputBorder(),
                  ),
                  items: opciones,
                  onChanged: _guardando || _sesionId != null
                      ? null
                      : (valor) => setState(() => _materiaId = valor ?? ''),
                );
              },
            ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(_t('Cronómetro', 'Cronômetro'),
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 16),
                    Text(_tiempo,
                        style: Theme.of(context)
                            .textTheme
                            .headlineLarge
                            ?.copyWith(fontWeight: FontWeight.bold, color: acento)),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _guardando ? null : _iniciarPausar,
                          icon: Icon(_estaCorriendo ? Icons.pause : Icons.play_arrow),
                          label: Text(_estaCorriendo
                              ? _t('Pausar', 'Pausar')
                              : _t('Iniciar / continuar', 'Iniciar / continuar')),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando || _sesionId == null
                              ? null : _confirmarDescarte,
                          icon: const Icon(Icons.restart_alt),
                          label: Text(_t('Descartar', 'Descartar')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _guardando || _sesionId == null || _segundosActuales < 60 ||
                              _segundosActuales > 86400
                          ? null
                          : () => _guardarSesion(_segundosActuales ~/ 60,
                              cronometro: true),
                      icon: const Icon(Icons.save_outlined),
                      label: Text(_t('Finalizar y guardar', 'Finalizar e salvar')),
                    ),
                    const SizedBox(height: 8),
                    Text(_t(
                      'Se guarda al menos 1 minuto completo. Podés pausar el cronómetro.',
                      'É necessário pelo menos 1 minuto completo. Você pode pausar.',
                    ), textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('Registro manual', 'Registro manual'),
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _minutosController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: _t('Minutos estudiados', 'Minutos estudados'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _guardando || _sesionId != null
                          ? null
                          : () => _guardarSesion(
                                int.tryParse(_minutosController.text.trim()) ?? 0,
                                cronometro: false,
                              ),
                      icon: const Icon(Icons.add),
                      label: Text(_t('Registrar minutos', 'Registrar minutos')),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            StreamBuilder<AppDocument>(
              stream: widget.repositorio.escucharUsuario,
              builder: (context, snapshot) {
                final valor = snapshot.data?.data()?['metaSemanalDias'];
                final dias = valor is num ? valor.toInt().clamp(1, 7) : 5;
                return Card(
                  child: ListTile(
                    leading: Icon(Icons.emoji_events_outlined, color: acento),
                    title: Text(_t('Meta semanal', 'Meta semanal')),
                    subtitle: Text(_t('$dias días por semana', '$dias dias por semana')),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: _guardando ? null : () => _configurarMeta(dias),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              _t('Cada día con una o más sesiones guardadas cuenta una sola vez para la meta. La semana empieza el lunes.',
                  'Cada dia com uma ou mais sessões salvas conta apenas uma vez. A semana começa na segunda-feira.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
              ),
      ),
    );
  }
}
