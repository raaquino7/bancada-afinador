import 'dart:math' as math;
import 'dart:typed_data';

import 'package:afinador/core/harmony.dart';
import 'package:afinador/core/key_detect.dart';
import 'package:flutter_test/flutter_test.dart';

const int rate = 48000;
const int size = 8192;
const int hop = 2048;

/// Acordes de violão (notas MIDI de cada corda tocada).
const Map<String, List<int>> chords = {
  'G': [43, 47, 50, 55, 59, 67],
  'D': [50, 57, 62, 66],
  'Em': [40, 47, 52, 55, 59, 64],
  'C': [48, 52, 55, 60, 64],
  'Am': [45, 52, 57, 60, 64],
  'Dm': [50, 57, 62, 65],
  'E7': [40, 47, 50, 56, 59, 64],
  'Eb': [51, 58, 63, 67],
  'Cm': [48, 55, 60, 63, 67],
  'Ab': [44, 51, 56, 60, 63, 68],
  'Bb': [46, 53, 58, 62, 65],
  'Gm': [43, 50, 55, 58, 62, 67],
};

/// Acorde dedilhado de cima a baixo: harmônicos, decaimento e um pouco de ruído.
Float32List strum(List<int> notes, double seconds, math.Random random) {
  final n = (rate * seconds).round();
  final out = Float32List(n);
  const amps = [1.0, 0.6, 0.4, 0.25, 0.15, 0.1];
  for (var j = 0; j < notes.length; j++) {
    final f = 440 * math.pow(2, (notes[j] - 69) / 12) * (1 + (random.nextDouble() - 0.5) * 0.004);
    final delay = (j * 0.012 * rate).round();
    for (var i = delay; i < n; i++) {
      final t = i / rate;
      final env = math.exp(-(i - delay) / rate * 1.5);
      var v = 0.0;
      for (var h = 0; h < amps.length; h++) {
        v += amps[h] * math.sin(2 * math.pi * f * (h + 1) * t + h);
      }
      out[i] += 0.08 * v * env;
    }
  }
  for (var i = 0; i < n; i++) {
    out[i] += 0.005 * (random.nextDouble() * 2 - 1);
  }
  return out;
}

/// Toca a sequência duas vezes e devolve os tons em ordem, como o app faz:
/// uma janela de 8192 a cada 2048 amostras, metade delas analisada.
List<KeyGuess> listen(List<String> progression, int seed) {
  final random = math.Random(seed);
  final parts = [
    for (var r = 0; r < 2; r++)
      for (final c in progression) strum(chords[c]!, 2, random),
  ];
  final audio = Float32List(parts.fold(0, (sum, p) => sum + p.length));
  var offset = 0;
  for (final p in parts) {
    audio.setRange(offset, offset + p.length, p);
    offset += p.length;
  }
  final analyzer = ChromaAnalyzer(sampleRate: rate.toDouble(), size: size);
  final estimator = KeyEstimator();
  var windows = 0;
  for (var i = 0; i + size <= audio.length; i += hop) {
    if (++windows % 2 != 0) continue;
    final chroma = analyzer.analyze(Float32List.sublistView(audio, i, i + size));
    if (chroma != null) estimator.add(chroma);
  }
  expect(estimator.frames, greaterThan(estimator.minFrames));
  return estimator.ranked();
}

void main() {
  test('FFT confere com a transformada direta', () {
    const n = 64;
    final random = math.Random(3);
    final x = [for (var i = 0; i < n; i++) random.nextDouble() - 0.5];
    final re = Float64List.fromList(x);
    final im = Float64List(n);
    fft(re, im);
    for (var k = 0; k < n; k++) {
      var sr = 0.0;
      var si = 0.0;
      for (var i = 0; i < n; i++) {
        sr += x[i] * math.cos(-2 * math.pi * k * i / n);
        si += x[i] * math.sin(-2 * math.pi * k * i / n);
      }
      expect(re[k], closeTo(sr, 1e-9));
      expect(im[k], closeTo(si, 1e-9));
    }
  });

  test('silêncio não vira cromagrama', () {
    final analyzer = ChromaAnalyzer(sampleRate: rate.toDouble(), size: size);
    expect(analyzer.analyze(Float32List(size)), isNull);
  });

  test('nota solta cai na classe certa', () {
    final analyzer = ChromaAnalyzer(sampleRate: rate.toDouble(), size: size);
    final chroma = analyzer.analyze(Float32List.sublistView(strum([57], 0.5, math.Random(4)), 0, size))!;
    var best = 0;
    for (var i = 1; i < 12; i++) {
      if (chroma[i] > chroma[best]) best = i;
    }
    expect(best, 9); // Lá
  });

  final cases = <(List<String>, MusicKey)>[
    (['G', 'D', 'Em', 'C'], const MusicKey(7, false)),
    (['Am', 'Dm', 'E7', 'Am'], const MusicKey(9, true)),
    (['Eb', 'Cm', 'Ab', 'Bb'], const MusicKey(3, false)),
    (['Gm', 'Cm', 'D', 'Gm'], const MusicKey(7, true)),
  ];
  for (final (progression, expected) in cases) {
    test('${progression.join(' ')} é ${expected.label}', () {
      final ranked = listen(progression, 1);
      expect(ranked.first.key, expected, reason: 'veio ${ranked.first.key.label}');
    });
  }

  test('o perfil exato de um tom é reconhecido nos 24 tons', () {
    for (final key in MusicKey.all) {
      final profile = key.minor ? minorProfile : majorProfile;
      final chroma = [for (var pc = 0; pc < 12; pc++) profile[(pc - key.tonicPc + 12) % 12]];
      expect(rankKeys(chroma).first.key, key, reason: key.label);
    }
  });
}
