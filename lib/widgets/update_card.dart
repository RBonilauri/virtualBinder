import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/data/updater.dart';
import 'package:virtualbinder/theme/theme.dart';

class Notice extends StatelessWidget {
  const new(this.message, {this.action, super.key});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: const BoxDecoration(color: Sober.white, borderRadius: Sober.radius),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [Text(message), ?action]),
  );
}

/// Sur l'accueil, seulement quand une version attend.
class UpdateCard extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(updaterProvider);
    final release = update.release;
    if (release == null || update.hidden) return const SizedBox();
    final updater = ref.read(updaterProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Notice(
        updateMessage(update),
        action: update.step == UpdateStep.downloading
            ? LinearProgressIndicator(value: update.progress == 0 ? null : update.progress)
            : Wrap(
                spacing: 8,
                children: [
                  FilledButton(onPressed: updater.install, child: const Text('Installer')),
                  TextButton(onPressed: updater.hide, child: const Text('Plus tard')),
                ],
              ),
      ),
    );
  }
}

String updateMessage(UpdateState update) => switch (update.step) {
  UpdateStep.idle => 'Version $currentVersion',
  UpdateStep.checking => 'Recherche d’une mise à jour…',
  UpdateStep.upToDate => 'Version $currentVersion, à jour',
  UpdateStep.available => 'La version ${update.release!.version} est prête.',
  UpdateStep.downloading => 'Téléchargement de la version ${update.release!.version}…',
  UpdateStep.installing => 'Android installe la mise à jour.',
  UpdateStep.checkFailed => 'Impossible de vérifier les mises à jour. Regarde ta connexion.',
  UpdateStep.installFailed =>
    'La mise à jour ne s’est pas installée. Réessaie, et autorise l’app à installer des applis si Android le demande.',
};
