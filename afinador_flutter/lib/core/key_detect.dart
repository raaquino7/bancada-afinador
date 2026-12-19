// Núcleo puro (sem Flutter): descobre o tom de uma música pelo som.
//
// 1. Cromagrama: a FFT de cada janela do microfone diz quanta energia há em
//    cada uma das 12 notas (Dó, Dó♯ … Si), em qualquer oitava. Funciona com
//    acordes, não só com notas soltas.
// 2. O cromagrama é somado ao longo do tempo, com um esquecimento lento, para
//    que uma troca de tom no meio da música apareça depois de alguns segundos.
// 3. O tom é o que melhor se parece com os perfis de Krumhansl e Kessler
//    (quanto cada nota "pertence" a um tom maior ou menor), por correlação.
//
// Validado com acordes sintéticos de violão (veja test/key_detect_test.dart).
import 'dart:math' as math;
import 'dart:typed_data';

import 'harmony.dart';

/// FFT complexa de base 2, no lugar. [re] e [im] têm o mesmo tamanho, potência de 2.
void fft(Float64List re, Float64List im) {
  final n = re.length;
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; (j & bit) != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final tr = re[i];
      re[i] = re[j];
      re[j] = tr;
      final ti = im[i];
      im[i] = im[j];
      im[j] = ti;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final angle = -2 * math.pi / len;
    final wr = math.cos(angle);
    final wi = math.sin(angle);
    final half = len >> 1;
    for (var i = 0; i < n; i += len) {
      var cr = 1.0;
      var ci = 0.0;
      for (var k = 0; k < half; k++) {
        final a = i + k;
        final b = a + half;
        final xr = re[b] * cr - im[b] * ci;
        final xi = re[b] * ci + im[b] * cr;
        re[b] = re[a] - xr;
        im[b] = im[a] - xi;
        re[a] += xr;
        im[a] += xi;
        final next = cr * wr - ci * wi;
        ci = cr * wi + ci * wr;
        cr = next;
      }
    }
  }
}

/// Transforma uma janela de áudio em 12 valores, um por nota, que somam 1.
class ChromaAnalyzer {
  ChromaAnalyzer({required this.sampleRate, required this.size, this.minFreq = 100, this.maxFreq = 2000})
      : _hann = Float64List(size),
        _re = Float64List(size),
        _im = Float64List(size),
        _mag = Float64List(size ~/ 2 + 1) {
    for (var i = 0; i < size; i++) {
      _hann[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / size);
    }
  }

  final double sampleRate;
  final int size;
  final double minFreq;
  final double maxFreq;

  final Float64List _hann;
  final Float64List _re;
  final Float64List _im;
  final Float64List _mag;

  /// Devolve null no silêncio.
  Float64List? analyze(Float32List window, {double a4 = 440}) {
    var energy = 0.0;
    for (var i = 0; i < size; i++) {
      final v = window[i];
      energy += v * v;
      _re[i] = v * _hann[i];
      _im[i] = 0;
    }
    if (math.sqrt(energy / size) < 0.01) return null;
    fft(_re, _im);

    final kMin = math.max(2, (minFreq * size / sampleRate).floor());
    final kMax = math.min(size ~/ 2 - 2, (maxFreq * size / sampleRate).ceil());
    var top = 0.0;
    for (var k = kMin - 1; k <= kMax + 1; k++) {
      _mag[k] = math.sqrt(_re[k] * _re[k] + _im[k] * _im[k]);
      if (k >= kMin && k <= kMax && _mag[k] > top) top = _mag[k];
    }
    if (top <= 0) return null;

    final chroma = Float64List(12);
    for (var k = kMin; k <= kMax; k++) {
      final b = _mag[k];
      // Só os picos do espectro, acima de 2% do maior.
      if (b < 0.02 * top || b <= _mag[k - 1] || b < _mag[k + 1]) continue;
      // Interpolação parabólica no logaritmo: frequência entre dois bins.
      final la = math.log(_mag[k - 1] + 1e-12);
      final lb = math.log(b + 1e-12);
      final lc = math.log(_mag[k + 1] + 1e-12);
      final den = la - 2 * lb + lc;
      final shift = den != 0 ? 0.5 * (la - lc) / den : 0.0;
      final freq = (k + shift) * sampleRate / size;
      final midi = 69 + 12 * math.log(freq / a4) / math.ln2;
      final nearest = midi.round();
      // Peso maior para picos no centro da nota; entre duas notas, nenhum.
      final centered = 1 - 2 * (midi - nearest).abs();
      if (centered <= 0) continue;
      chroma[nearest % 12] += math.sqrt(b) * centered;
    }
    var sum = 0.0;
    for (final v in chroma) {
      sum += v;
    }
    if (sum <= 0) return null;
    for (var i = 0; i < 12; i++) {
      chroma[i] /= sum;
    }
    return chroma;
  }
}

/// Perfis de Krumhansl e Kessler, a partir da tônica.
const List<double> majorProfile = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88];
const List<double> minorProfile = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17];

class KeyGuess {
  const KeyGuess(this.key, this.score);
  final MusicKey key;

  /// Correlação de −1 a 1.
  final double score;
}

enum KeyCertainty { listening, likely, confident }

/// Soma os cromagramas e estima o tom.
class KeyEstimator {
  KeyEstimator({this.decay = 0.997, this.minFrames = 25});

  /// Esquecimento por quadro. Com ~11 quadros por segundo, 0,997 dá meia-vida
  /// de uns 20 segundos.
  final double decay;

  /// Quadros com som antes de arriscar um tom (uns 2 segundos).
  final int minFrames;

  final Float64List _sum = Float64List(12);
  int _frames = 0;

  int get frames => _frames;

  /// Quanto de cada nota foi ouvido, de 0 a 1 (a mais ouvida vale 1).
  List<double> get heard {
    final top = _sum.reduce(math.max);
    return [for (final v in _sum) top > 0 ? v / top : 0.0];
  }

  void add(Float64List chroma) {
    for (var i = 0; i < 12; i++) {
      _sum[i] = _sum[i] * decay + chroma[i];
    }
    _frames++;
  }

  void reset() {
    _sum.fillRange(0, 12, 0);
    _frames = 0;
  }

  /// Os 24 tons, do mais provável ao menos.
  List<KeyGuess> ranked() => rankKeys(_sum);

  KeyCertainty certainty(List<KeyGuess> ranked) {
    if (_frames < minFrames || ranked.isEmpty) return KeyCertainty.listening;
    final best = ranked[0].score;
    final margin = best - ranked[1].score;
    return best >= 0.8 && margin >= 0.03 ? KeyCertainty.confident : KeyCertainty.likely;
  }
}

double _correlation(List<double> x, List<double> y, int shift) {
  var mx = 0.0;
  var my = 0.0;
  for (var i = 0; i < 12; i++) {
    mx += x[i];
    my += y[i];
  }
  mx /= 12;
  my /= 12;
  var cov = 0.0;
  var dx = 0.0;
  var dy = 0.0;
  for (var i = 0; i < 12; i++) {
    final a = x[i] - mx;
    final b = y[((i - shift) % 12 + 12) % 12] - my;
    cov += a * b;
    dx += a * a;
    dy += b * b;
  }
  if (dx == 0 || dy == 0) return 0;
  return cov / math.sqrt(dx * dy);
}

/// Ordena os 24 tons pela semelhança com [chroma].
List<KeyGuess> rankKeys(List<double> chroma) {
  final guesses = <KeyGuess>[
    for (var pc = 0; pc < 12; pc++) KeyGuess(MusicKey(pc, false), _correlation(chroma, majorProfile, pc)),
    for (var pc = 0; pc < 12; pc++) KeyGuess(MusicKey(pc, true), _correlation(chroma, minorProfile, pc)),
  ];
  guesses.sort((a, b) => b.score.compareTo(a.score));
  return guesses;
}
