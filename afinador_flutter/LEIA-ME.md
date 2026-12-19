# Afinador de Violão e Cordas

App Flutter (iOS e Android) com afinador, metrônomo e detector de tom. Identificador: `com.raaquino.afinador`. Marca: Bancada.

A aba **Tom** ouve a música pelo microfone, descobre o tom (maior ou menor) e mostra o campo harmônico, a escala e progressões comuns. Também dá para escolher o tom à mão.

## Como rodar

1. `flutter pub get`
2. `flutter analyze` e `flutter test`
3. `flutter run` (simulador, emulador ou aparelho conectado)

O protótipo web de referência (comportamento e visual) está em `../tarraxa.html`.

## Estrutura

- `lib/core/` lógica pura: detecção de nota (YIN), afinações, síntese dos sons, teoria (`harmony.dart`: tons, escalas, campo harmônico) e detecção de tom (`key_detect.dart`: FFT, cromagrama e perfis de Krumhansl e Kessler).
- `lib/audio/` microfone (`record`) e saída de som (`flutter_soloud`).
- `lib/ui/` telas do afinador, do metrônomo e do tom, tema e componentes.
- `test/` testes da detecção de nota e de tom, da teoria, do metrônomo e do layout.
