import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/widgets/shine.dart';

void main() {
  Item card({String variant = '', String object = ''}) =>
      Item(id: '1', personId: 'moi', name: 'x', variant: variant, objectType: object);

  test('la version notée passe avant la rareté', () {
    expect(shineOf(card(variant: 'Reverse'), 'Hyper rare'), Shine.reverse);
    expect(shineOf(card(variant: 'Master Ball'), 'Common'), Shine.masterBall);
    expect(shineOf(card(variant: 'Poké Ball'), 'Common'), Shine.pokeBall);
    expect(shineOf(card(variant: 'Cosmos'), null), Shine.cosmos);
    expect(shineOf(card(variant: 'Holo'), 'Common'), Shine.holo);
  });

  test('sans version notée, la rareté décide', () {
    expect(shineOf(card(), 'Commune'), Shine.none);
    expect(shineOf(card(), 'Holo Rare V'), Shine.holo);
    expect(shineOf(card(), 'Double rare'), Shine.holo);
    expect(shineOf(card(), 'Illustration spéciale rare'), Shine.fullArt);
    expect(shineOf(card(), 'Ultra Rare'), Shine.fullArt);
    expect(shineOf(card(), 'Hyper rare'), Shine.gold);
    expect(shineOf(card(), 'Secret Rare'), Shine.gold);
    expect(shineOf(card(), null), Shine.none);
  });

  test('un objet ne brille pas', () {
    expect(shineOf(card(variant: 'Holo', object: 'peluche'), 'Hyper rare'), Shine.none);
  });

  test('la lumière suit l’inclinaison, sans sortir de la carte', () {
    expect(lightFromTilt(0, 5), const Offset(.5, .5));
    expect(lightFromTilt(-4, 5).dx, 1);
    expect(lightFromTilt(40, -40), Offset.zero);
  });
}
