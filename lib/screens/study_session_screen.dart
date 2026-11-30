import 'dart:async';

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

class _StudySessionScreenState extends State<StudySessionScreen> {
  static const Color bordo = Color(0xFF670810);
  final Stopwatch _reloj = Stopwatch();
  final TextEditingController _minutosController = TextEditingController();
  Timer? _actualizador;
  String _materiaId = '';
  bool _guardando = false;
  bool _salidaConfirmada = false;

  String _t(String es, String pt) =>
      Localizations.localeOf(context).languageCode == 'pt' ? pt : es;

  String get _tiempo {
    final total = _reloj.elapsed.inSeconds;
    final horas = (total ~/ 3600).toString().padLeft(2, '0');
    final minutos = ((total ~/ 60) % 60).toString().padLeft(2, '0');
    final segundos = (total % 60).toString().padLeft(2, '0');
    return '$horas:$minutos:$segundos';
  }

  void _iniciarPausar() {
    if (_reloj.isRunning) {
      _reloj.stop();
      _actualizador?.cancel();
    } else {
      _reloj.start();
      _actualizador?.cancel();
      _actualizador = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
    setState(() {});
  }

  Future<void> _guardarSesion(int minutos, {required bool cronometro}) async {
    if (_guardando) return;
    if (minutos < 1 || minutos > 1440) {
      _mensaje(_t('Ingresá entre 1 y 1440 minutos.', 'Informe de 1 a 1440 minutos.'));
      return;
    }
    setState(() => _guardando = true);
    try {
      await widget.repositorio.registrarEstudio(
        minutos: minutos,
        materiaId: _materiaId,
      );
      if (!mounted) return;
      if (cronometro) {
        _reloj.stop();
        _reloj.reset();
        _actualizador?.cancel();
      } else {
        _minutosController.clear();
      }
      setState(() {});
      _mensaje(_t('¡Sesión guardada! Tu meta semanal se actualizará.',
          'Sessão salva! Sua meta semanal será atualizada.'));
    } catch (_) {
      if (mounted) {
        _mensaje(_t('No se pudo guardar. Revisá tu conexión e intentá de nuevo.',
            'Não foi possível salvar. Verifique sua conexão e tente novamente.'));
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
    if (_reloj.elapsed == Duration.zero) return true;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(_t('¿Salir sin guardar?', 'Sair sem salvar?')),
            content: Text(_t(
                'El tiempo que no guardaste se perderá.',
                'O tempo não salvo será perdido.')),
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
    _actualizador?.cancel();
    _reloj.stop();
    _minutosController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final acento = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFE57373)
        : bordo;
    return PopScope(
      canPop: _salidaConfirmada || _reloj.elapsed == Duration.zero,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _confirmarSalida() && context.mounted) {
          setState(() => _salidaConfirmada = true);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Sesiones de estudio', 'Sessões de estudo')),
          backgroundColor: bordo,
          foregroundColor: Colors.white,
        ),
        body: ListView(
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
                  onChanged: _guardando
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
                          icon: Icon(_reloj.isRunning ? Icons.pause : Icons.play_arrow),
                          label: Text(_reloj.isRunning
                              ? _t('Pausar', 'Pausar')
                              : _t('Iniciar / continuar', 'Iniciar / continuar')),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando || _reloj.elapsed == Duration.zero
                              ? null
                              : () {
                                  _reloj.stop();
                                  _actualizador?.cancel();
                                  _reloj.reset();
                                  setState(() {});
                                },
                          icon: const Icon(Icons.restart_alt),
                          label: Text(_t('Reiniciar', 'Reiniciar')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _guardando || _reloj.elapsed.inMinutes < 1 ||
                              _reloj.elapsed.inMinutes > 1440
                          ? null
                          : () => _guardarSesion(_reloj.elapsed.inMinutes,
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
                      onPressed: _guardando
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
    );
  }
}
