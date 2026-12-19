import 'package:afinador/core/harmony.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> labels(Iterable<dynamic> items) => [for (final i in items) i.label as String];

void main() {
  test('campo harmônico de Sol maior', () {
    const key = MusicKey(7, false);
    expect(key.label, 'G maior');
    expect(key.solfegeLabel, 'Sol maior');
    expect(labels(key.scale), ['G', 'A', 'B', 'C', 'D', 'E', 'F♯']);
    expect(labels(key.field), ['G', 'Am', 'Bm', 'C', 'D', 'Em', 'F♯°']);
    expect([for (final c in key.field) c.numeral], ['I', 'ii', 'iii', 'IV', 'V', 'vi', 'vii°']);
  });

  test('tons com muitos acidentes saem com a grafia certa', () {
    expect(labels(const MusicKey(6, false).scale), ['F♯', 'G♯', 'A♯', 'B', 'C♯', 'D♯', 'E♯']);
    expect(labels(const MusicKey(3, false).field), ['E♭', 'Fm', 'Gm', 'A♭', 'B♭', 'Cm', 'D°']);
    expect(labels(const MusicKey(10, true).scale), ['B♭', 'C', 'D♭', 'E♭', 'F', 'G♭', 'A♭']);
    expect(labels(const MusicKey(10, true).field), ['B♭m', 'C°', 'D♭', 'E♭m', 'Fm', 'G♭', 'A♭']);
    expect(labels(const MusicKey(3, true).scale), ['D♯', 'E♯', 'F♯', 'G♯', 'A♯', 'B', 'C♯']);
    expect(const MusicKey(6, false).solfegeLabel, 'Fá sustenido maior');
    expect(const MusicKey(1, false).label, 'D♭ maior');
  });

  test('os 24 tons: uma letra por grau e as alturas certas', () {
    const major = [0, 2, 4, 5, 7, 9, 11];
    const minor = [0, 2, 3, 5, 7, 8, 10];
    for (final key in MusicKey.all) {
      final scale = key.scale;
      expect(scale.map((n) => n.letter).toSet().length, 7, reason: key.label);
      expect(scale.first.pitchClass, key.tonicPc, reason: key.label);
      final steps = key.minor ? minor : major;
      for (var k = 0; k < 7; k++) {
        expect(scale[k].pitchClass, (key.tonicPc + steps[k]) % 12, reason: '${key.label}, grau ${k + 1}');
        expect(scale[k].accidental.abs(), lessThanOrEqualTo(1), reason: '${key.label}, grau ${k + 1}');
      }
    }
  });

  test('relativos e progressões', () {
    expect(const MusicKey(7, false).relative, const MusicKey(4, true));
    expect(const MusicKey(9, true).relative, const MusicKey(0, false));
    const g = MusicKey(7, false);
    final pop = g.progressions.first;
    expect([for (final d in pop.degrees) g.field[d].label], ['G', 'D', 'Em', 'C']);
    const am = MusicKey(9, true);
    expect(labels(am.field), ['Am', 'B°', 'C', 'Dm', 'Em', 'F', 'G']);
  });
}
