import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

/// La brillance d'une carte, qui décide de son reflet à l'écran.
enum Shine {
  none,

  /// Reflet arc-en-ciel sur l'illustration.
  holo,

  /// Reflet sur tout le cadre, sauf l'illustration.
  reverse,

  /// Texture et reflet sur toute la carte (full art, ultra rare, illustration rare…).
  fullArt,

  /// Paillettes dorées sur toute la carte (hyper rare, secrète).
  gold,

  /// Étoiles sur l'illustration.
  cosmos,

  /// Motif de Poké Balls sur le cadre.
  pokeBall,

  /// Motif de Master Balls violettes sur le cadre.
  masterBall,
}

/// La brillance d'après la version notée, sinon d'après la rareté du catalogue.
Shine shineOf(Item item, String? rarity) {
  if (item.isObject) return Shine.none;
  final variant = fold(item.variant);
  if (variant.contains('master')) return Shine.masterBall;
  if (variant.contains('ball')) return Shine.pokeBall;
  if (variant.contains('cosmos')) return Shine.cosmos;
  if (variant.contains('reverse')) return Shine.reverse;
  if (variant.contains('holo')) return Shine.holo;
  final kind = fold(rarity ?? '');
  bool any(List<String> words) => words.any(kind.contains);
  if (any(const ['hyper', 'secret', 'secrete', 'crown', 'couronne'])) return Shine.gold;
  if (any(const [
    'ultra',
    'illustration',
    'full art',
    'shiny',
    'chromatique',
    'character',
    'black white',
    'noir blanc',
    'rgb',
    'futuristic',
    'triple',
    'radiant',
    'radieux',
  ])) {
    return Shine.fullArt;
  }
  if (any(const [
    'holo',
    'double rare',
    'prime',
    'ace spec',
    'amazing',
    'magnifique',
    'legend',
    'legende',
    'shining',
    'pikachu rare',
    'mega attack',
    'high tech',
  ])) {
    return Shine.holo;
  }
  return Shine.none;
}
