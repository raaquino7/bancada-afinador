import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/mic_input.dart';
import '../core/harmony.dart';
import '../core/key_detect.dart';
import '../core/pitch.dart';
import 'note_text.dart';
import 'theme.dart';
import 'widgets.dart';

/// Aba "Tom": ouve a música pelo microfone, descobre o tom e mostra o campo
/// harmônico. Também dá para escolher o tom à mão, sem microfone.
class KeyPage extends StatefulWidget {
  const KeyPage({super.key, required this.palette, required this.active});

  final Palette palette;

  /// Falso quando outra aba está na tela ou o app foi para segundo plano.
  final bool active;

  @override
  State<KeyPage> createState() => _KeyPageState();
}

class _KeyPageState extends State<KeyPage> {
  final MicInput _mic = MicInput();
  final ChromaAnalyzer _analyzer = ChromaAnalyzer(
    sampleRate: MicInput.sampleRate.toDouble(),
    size: MicInput.windowSize,
  );
  final KeyEstimator _estimator = KeyEstimator();

  bool _running = false;
  String _message = '';
  double _a4 = 440;
  int _windows = 0;
  int _analyzed = 0;

  List<KeyGuess> _ranked = const [];
  KeyCertainty _certainty = KeyCertainty.listening;
  List<double> _heard = List<double>.filled(12, 0);

  /// Tom escolhido à mão; null = detectar pelo som.
  MusicKey? _manual;

  @override
  void initState() {
    super.initState();
    _mic.onWindow = _onWindow;
    _loadPrefs();
  }

  @override
  void didUpdateWidget(KeyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && _running) _stopMic();
  }

  @override
  void dispose() {
    _mic.dispose();
    super.dispose();
  }

  // ---------- Preferências ----------

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      final a4 = prefs.getDouble('a4');
      if (a4 != null && a4 >= 415 && a4 <= 466) _a4 = a4;
      final manual = prefs.getInt('key_manual') ?? -1;
      if (manual >= 0 && manual < MusicKey.all.length) _manual = MusicKey.all[manual];
    });
  }

  Future<void> _saveManual() async {
    final prefs = await SharedPreferences.getInstance();
    final manual = _manual;
    await prefs.setInt('key_manual', manual == null ? -1 : MusicKey.all.indexOf(manual));
  }

  // ---------- Microfone ----------

  Future<void> _startMic() async {
    setState(() => _message = '');
    // O Lá de referência é o do afinador: pode ter mudado lá.
    final prefs = await SharedPreferences.getInstance();
    final a4 = prefs.getDouble('a4');
    if (a4 != null && a4 >= 415 && a4 <= 466) _a4 = a4;
    bool granted;
    try {
      granted = await _mic.start();
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    if (!granted) {
      setState(() {
        _message = 'Não foi possível usar o microfone. Libere o acesso nos ajustes do aparelho e tente de novo.';
      });
      return;
    }
    setState(() {
      _running = true;
      // Ligar o microfone volta para a detecção automática.
      _manual = null;
    });
    _saveManual();
  }

  Future<void> _stopMic() async {
    _running = false;
    await _mic.stop();
    if (mounted) setState(() {});
  }

  void _onWindow(Float32List window) {
    if (!_running) return;
    // Metade das janelas basta (umas 11 por segundo) e poupa bateria.
    if (++_windows % 2 != 0) return;
    final chroma = _analyzer.analyze(window, a4: _a4);
    if (chroma == null) return;
    _estimator.add(chroma);
    // A tela é atualizada umas 4 vezes por segundo.
    if (++_analyzed % 3 != 0 || !mounted) return;
    final ranked = _estimator.ranked();
    setState(() {
      _ranked = ranked;
      _certainty = _estimator.certainty(ranked);
      _heard = _estimator.heard;
    });
  }

  void _restart() {
    _estimator.reset();
    setState(() {
      _ranked = const [];
      _certainty = KeyCertainty.listening;
      _heard = List<double>.filled(12, 0);
    });
  }

  void _choose(MusicKey? key) {
    setState(() => _manual = key);
    _saveManual();
  }

  // ---------- Tela ----------

  MusicKey? get _shown {
    final manual = _manual;
    if (manual != null) return manual;
    if (_ranked.isEmpty || _certainty == KeyCertainty.listening) return null;
    return _ranked.first.key;
  }

  String get _status {
    if (_manual != null) return 'Tom escolhido por você';
    if (_ranked.isEmpty || _certainty == KeyCertainty.listening) {
      return _running ? 'Ouvindo… toque por alguns segundos' : 'Ligue o microfone e toque a música';
    }
    return _certainty == KeyCertainty.confident ? 'Tom identificado' : 'Tom provável';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final key = _shown;
    final alternative = _manual == null && key != null && _ranked.length > 1 ? _ranked[1].key : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerBox(
          value: _manual == null ? 0 : MusicKey.all.indexOf(_manual!) + 1,
          labels: ['Detectar pelo som', for (final k in MusicKey.all) k.solfegeLabel],
          onChanged: (i) => _choose(i == 0 ? null : MusicKey.all[i - 1]),
          palette: p,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 18, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_status, textAlign: TextAlign.center, style: bodyStyle(14, p.muted)),
                const SizedBox(height: 6),
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: NoteText(key?.label ?? '–', style: displayStyle(56, key == null ? p.line : p.text)),
                  ),
                ),
                SizedBox(
                  height: 22,
                  child: Text(
                    key?.solfegeLabel ?? '',
                    textAlign: TextAlign.center,
                    style: bodyStyle(15, p.muted),
                  ),
                ),
                SizedBox(
                  height: 38,
                  child: alternative == null
                      ? null
                      : Center(
                          child: LinkButton(
                            icon: Icons.swap_horiz_rounded,
                            label: 'Também pode ser ${alternative.label}',
                            onPressed: () => _choose(alternative),
                            palette: p,
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                _label('Notas ouvidas', p),
                const SizedBox(height: 8),
                _HeardBars(heard: _heard, keyShown: key, palette: p),
                const SizedBox(height: 22),
                _label(key == null ? 'Campo harmônico' : 'Campo harmônico de ${key.label}', p),
                const SizedBox(height: 8),
                _field(key, p),
                if (key != null) ...[
                  const SizedBox(height: 22),
                  _label('Progressões no tom', p),
                  const SizedBox(height: 4),
                  for (final prog in key.progressions) _progression(key, prog, p),
                ],
              ],
            ),
          ),
        ),
        PrimaryButton(
          label: _running ? 'Desligar microfone' : 'Ligar microfone',
          active: _running,
          onPressed: () => _running ? _stopMic() : _startMic(),
          palette: p,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: LinkButton(
                  icon: Icons.refresh_rounded,
                  label: 'Recomeçar',
                  onPressed: _restart,
                  palette: p,
                ),
              ),
            ),
            if (_manual != null)
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: LinkButton(
                    icon: Icons.hearing_rounded,
                    label: 'Detectar pelo som',
                    onPressed: () => _choose(null),
                    palette: p,
                  ),
                ),
              ),
          ],
        ),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_message, style: bodyStyle(13, const Color(0xFFC2331C))),
          ),
      ],
    );
  }

  Widget _label(String text, Palette p) {
    return NoteText(text, style: bodyStyle(13, p.muted, weight: FontWeight.w600));
  }

  Widget _field(MusicKey? key, Palette p) {
    final chords = key?.field;
    return Row(
      children: [
        for (var k = 0; k < 7; k++) ...[
          if (k > 0) const SizedBox(width: 5),
          Expanded(child: _tile(chords?[k], k == 0, p)),
        ],
      ],
    );
  }

  Widget _tile(Chord? chord, bool tonic, Palette p) {
    final strong = tonic && chord != null;
    final fg = strong ? p.onBrand : p.text;
    return Semantics(
      label: chord == null ? null : 'Grau ${chord.numeral}, ${spokenNote(chord.label)}',
      excludeSemantics: true,
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: strong ? p.brand : Colors.transparent,
          border: Border.all(color: strong ? p.brand : p.line, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(chord?.numeral ?? '', style: bodyStyle(11.5, strong ? p.onBrand : p.muted)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: NoteText(chord?.label ?? '–', style: displayStyle(17, chord == null ? p.line : fg)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progression(MusicKey key, Progression prog, Palette p) {
    final field = key.field;
    final numerals = prog.degrees.map((d) => field[d].numeral).join('–');
    final chords = prog.degrees.map((d) => field[d].label).join('  –  ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(prog.name, style: bodyStyle(13, p.muted)),
                const SizedBox(height: 2),
                NoteText(chords, style: bodyStyle(16, p.text, weight: FontWeight.w600)),
              ],
            ),
          ),
          Text(numerals, style: bodyStyle(13, p.muted)),
        ],
      ),
    );
  }
}

/// Doze barras, uma por nota: quanto cada nota soou. As notas do tom ficam na
/// cor da marca, as outras em cinza.
class _HeardBars extends StatelessWidget {
  const _HeardBars({required this.heard, required this.keyShown, required this.palette});

  final List<double> heard;
  final MusicKey? keyShown;
  final Palette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final scale = keyShown?.scale ?? const <SpelledNote>[];
    final inKey = {for (final n in scale) n.pitchClass: n.label};
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var pc = 0; pc < 12; pc++) ...[
          if (pc > 0) const SizedBox(width: 4),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 54,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 4 + 50 * heard[pc].clamp(0.0, 1.0).toDouble(),
                      decoration: BoxDecoration(
                        color: inKey.containsKey(pc) ? p.brand : p.line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: NoteText(
                    inKey[pc] ?? noteNames[pc],
                    style: bodyStyle(11.5, inKey.containsKey(pc) ? p.text : p.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
