// Núcleo puro (sem Flutter): tons, escalas, campo harmônico e progressões.
// Cada escala usa cada letra uma vez, então a grafia sai certa em todos os
// tons: Fá sustenido maior tem E♯, Si bemol menor tem D♭ e G♭.

const String _sharp = '♯';
const String _flat = '♭';
const String _letters = 'CDEFGAB';
const List<int> _natural = [0, 2, 4, 5, 7, 9, 11];
const Map<String, String> _solfege = {
  'C': 'Dó', 'D': 'Ré', 'E': 'Mi', 'F': 'Fá', 'G': 'Sol', 'A': 'Lá', 'B': 'Si',
};

const List<int> _majorSteps = [0, 2, 4, 5, 7, 9, 11];
const List<int> _minorSteps = [0, 2, 3, 5, 7, 8, 10]; // menor natural

/// Grafia da tônica de cada tom, pela classe de altura (0 = Dó).
/// Maiores: a do ciclo de quintas mais usada em cifras.
const List<String> _majorTonics = [
  'C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B',
];
const List<String> _minorTonics = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B',
];

String _sign(int accidental) {
  switch (accidental) {
    case 1:
      return _sharp;
    case 2:
      return '$_sharp$_sharp';
    case -1:
      return _flat;
    case -2:
      return '$_flat$_flat';
    default:
      return '';
  }
}

/// Uma nota escrita: letra e acidente (−2 a +2).
class SpelledNote {
  const SpelledNote(this.letter, this.accidental);

  final String letter;
  final int accidental;

  int get pitchClass => (_natural[_letters.indexOf(letter)] + accidental + 12) % 12;

  /// "F♯", "B♭".
  String get label => '$letter${_sign(accidental)}';

  /// "Fá♯", "Si♭".
  String get solfege => '${_solfege[letter]!}${_sign(accidental)}';

  /// "Fá sustenido", "Si bemol", para títulos e leitores de tela.
  String get solfegeWords {
    final words = {1: ' sustenido', 2: ' dobrado sustenido', -1: ' bemol', -2: ' dobrado bemol'};
    return '${_solfege[letter]!}${words[accidental] ?? ''}';
  }

  /// "C#", "Bb", "F" → nota escrita.
  factory SpelledNote.parse(String text) {
    final letter = text[0];
    var accidental = 0;
    for (final ch in text.substring(1).split('')) {
      if (ch == '#') accidental++;
      if (ch == 'b') accidental--;
    }
    return SpelledNote(letter, accidental);
  }
}

/// Escala de sete notas a partir de [tonic], uma letra por grau.
List<SpelledNote> spellScale(SpelledNote tonic, List<int> steps) {
  final start = _letters.indexOf(tonic.letter);
  final pc = tonic.pitchClass;
  final notes = <SpelledNote>[];
  for (var k = 0; k < 7; k++) {
    final index = (start + k) % 7;
    final target = (pc + steps[k]) % 12;
    // Diferença entre a nota pedida e a letra natural, entre −6 e +5.
    final diff = ((target - _natural[index]) % 12 + 18) % 12 - 6;
    notes.add(SpelledNote(_letters[index], diff));
  }
  return notes;
}

class Chord {
  const Chord(this.root, this.quality, this.numeral);

  final SpelledNote root;

  /// '' maior, 'm' menor, '°' diminuto.
  final String quality;

  /// Grau em algarismo romano: I, ii, vii°…
  final String numeral;

  String get label => '${root.label}$quality';
}

class Progression {
  const Progression(this.name, this.degrees);
  final String name;
  final List<int> degrees;
}

class MusicKey {
  const MusicKey(this.tonicPc, this.minor);

  /// Classe de altura da tônica: 0 = Dó … 11 = Si.
  final int tonicPc;
  final bool minor;

  static final List<MusicKey> all = [
    for (var pc = 0; pc < 12; pc++) MusicKey(pc, false),
    for (var pc = 0; pc < 12; pc++) MusicKey(pc, true),
  ];

  SpelledNote get tonic => SpelledNote.parse((minor ? _minorTonics : _majorTonics)[tonicPc]);

  String get modeName => minor ? 'menor' : 'maior';

  /// "G maior", "F♯ menor".
  String get label => '${tonic.label} $modeName';

  /// "Sol maior", "Fá sustenido menor".
  String get solfegeLabel => '${tonic.solfegeWords} $modeName';

  List<SpelledNote> get scale => spellScale(tonic, minor ? _minorSteps : _majorSteps);

  static const List<String> _majorQualities = ['', 'm', 'm', '', '', 'm', '°'];
  static const List<String> _minorQualities = ['m', '°', '', 'm', 'm', '', ''];
  static const List<String> _majorNumerals = ['I', 'ii', 'iii', 'IV', 'V', 'vi', 'vii°'];
  static const List<String> _minorNumerals = ['i', 'ii°', 'III', 'iv', 'v', 'VI', 'VII'];

  /// Os sete acordes do campo harmônico (tríades).
  List<Chord> get field {
    final notes = scale;
    final qualities = minor ? _minorQualities : _majorQualities;
    final numerals = minor ? _minorNumerals : _majorNumerals;
    return [for (var k = 0; k < 7; k++) Chord(notes[k], qualities[k], numerals[k])];
  }

  /// O tom relativo: mesmas notas, outra tônica.
  MusicKey get relative => minor ? MusicKey((tonicPc + 3) % 12, false) : MusicKey((tonicPc + 9) % 12, true);

  List<Progression> get progressions => minor
      ? const [
          Progression('Balada', [0, 5, 2, 6]),
          Progression('Clássica', [0, 3, 4, 0]),
          Progression('Rock', [0, 6, 5, 6]),
        ]
      : const [
          Progression('Pop', [0, 4, 5, 3]),
          Progression('Jazz', [1, 4, 0]),
          Progression('Anos 50', [0, 5, 3, 4]),
        ];

  /// Funções harmônicas: tônica, subdominante e dominante.
  List<(String, List<int>)> get functions => const [
        ('Tônica', [0, 2, 5]),
        ('Subdominante', [1, 3]),
        ('Dominante', [4, 6]),
      ];

  @override
  bool operator ==(Object other) => other is MusicKey && other.tonicPc == tonicPc && other.minor == minor;

  @override
  int get hashCode => tonicPc * 2 + (minor ? 1 : 0);
}
