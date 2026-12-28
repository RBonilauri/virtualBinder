import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/files.dart';
import 'package:virtualbinder/data/updater.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Instrument Sans',
    ], await rootBundle.loadString('assets/fonts/OFL-InstrumentSans.txt'));
  });
  final files = AppFiles(Directory('${(await getApplicationSupportDirectory()).path}/virtualbinder'));
  final Library library;
  try {
    library = await files.load();
  } on Exception {
    // On ne remplace jamais une collection illisible par une collection vide.
    runApp(_Damaged(files: files));
    return;
  }
  final container = ProviderContainer(
    overrides: [filesProvider.overrideWithValue(files), initialLibraryProvider.overrideWithValue(library)],
  );
  runApp(UncontrolledProviderScope(container: container, child: const VirtualBinderApp()));
  unawaited(container.read(catalogStateProvider.notifier).start());
  unawaited(container.read(updaterProvider.notifier).checkQuietly());
}

class VirtualBinderApp extends StatelessWidget {
  const new({this.home = const ShelfScreen(), super.key});

  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'virtualBinder',
    debugShowCheckedModeBanner: false,
    theme: soberTheme(),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}

class _Damaged extends StatelessWidget {
  const new({required this.files});

  final AppFiles files;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: soberTheme(),
    home: Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Sober.gutter),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text('Collection illisible', style: soberTheme().textTheme.headlineSmall),
              Text(
                'Le fichier de ta collection est abîmé et rien n’a été effacé. '
                'Ferme l’app et rouvre-la. Si ça continue, envoie ce chemin à Claude : ${files.root.path}',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
