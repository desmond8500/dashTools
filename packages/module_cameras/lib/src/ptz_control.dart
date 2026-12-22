import 'dart:async';

import 'package:cam_net/cam_net.dart';
import 'package:dash_core/dash_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Pavé directionnel, zoom, vitesse et positions mémorisées.
///
/// La caméra bouge tant qu'un bouton est maintenu.
class PtzControl extends StatefulWidget {
  const PtzControl({super.key, required this.ptz, this.onActivity});

  final PtzController ptz;

  /// Appelé à chaque commande, pour rafraîchir l'aperçu plus vite.
  final VoidCallback? onActivity;

  @override
  State<PtzControl> createState() => _PtzControlState();
}

class _PtzControlState extends State<PtzControl> {
  double _speed = 0.5;
  List<PtzPreset> _presets = const [];
  PtzPreset? _preset;
  bool _busy = false;
  Timer? _moving;

  PtzDriver get driver => widget.ptz.driver;

  @override
  void initState() {
    super.initState();
    widget.ptz.onError = (e) => _snack('PTZ : ${e.message}', error: true);
    _loadPresets();
  }

  @override
  void dispose() {
    _moving?.cancel();
    widget.ptz.onError = null;
    // Onglet changé ou fiche fermée bouton enfoncé.
    unawaited(widget.ptz.stop());
    super.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? Theme.of(context).colorScheme.error : null));
  }

  Future<void> _loadPresets() async {
    try {
      final list = await driver.presets();
      if (!mounted) return;
      setState(() {
        _presets = list;
        _preset = list.where((p) => p.id == _preset?.id).firstOrNull;
      });
    } on CameraException {
      // Certaines caméras n'ont pas de positions : le menu reste vide.
    }
  }

  void _start(int pan, int tilt, int zoom) {
    widget.ptz.move(PtzMove(pan: pan * _speed, tilt: tilt * _speed, zoom: zoom * _speed));
    widget.onActivity?.call();
    _moving?.cancel();
    _moving = Timer.periodic(const Duration(seconds: 1), (_) => widget.onActivity?.call());
  }

  void _stop() {
    _moving?.cancel();
    widget.ptz.move(PtzMove.stop);
    widget.onActivity?.call();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      widget.onActivity?.call();
      _snack(done);
    } on CameraException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _PresetDialog(named: driver.namedPresets, suggestion: 'Position ${_presets.length + 1}'),
    );
    if (name == null || !mounted) return;
    await _run(() => driver.addPreset(name), 'Position enregistrée dans la caméra');
    await _loadPresets();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget hold(String label, IconData icon, {int pan = 0, int tilt = 0, int zoom = 0}) => _HoldButton(
      key: Key('ptz:$pan,$tilt,$zoom'),
      label: label,
      icon: icon,
      onStart: () => _start(pan, tilt, zoom),
      onStop: _stop,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Maintenez un bouton pour bouger la caméra, relâchez pour l\'arrêter.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 28,
          runSpacing: 14,
          children: [
            if (driver.panTilt)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      hold('Haut gauche', Icons.north_west, pan: -1, tilt: 1),
                      hold('Haut', Icons.keyboard_arrow_up, tilt: 1),
                      hold('Haut droite', Icons.north_east, pan: 1, tilt: 1),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      hold('Gauche', Icons.keyboard_arrow_left, pan: -1),
                      SizedBox.square(
                        dimension: _HoldButton.size + 6,
                        child: Icon(Icons.control_camera, color: theme.colorScheme.outline),
                      ),
                      hold('Droite', Icons.keyboard_arrow_right, pan: 1),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      hold('Bas gauche', Icons.south_west, pan: -1, tilt: -1),
                      hold('Bas', Icons.keyboard_arrow_down, tilt: -1),
                      hold('Bas droite', Icons.south_east, pan: 1, tilt: -1),
                    ],
                  ),
                ],
              ),
            if (driver.zoom)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  hold('Zoom avant', Icons.zoom_in, zoom: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('Zoom', style: theme.textTheme.titleSmall),
                  ),
                  hold('Zoom arrière', Icons.zoom_out, zoom: -1),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text('Vitesse', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            Expanded(
              child: Slider(
                key: const Key('ptzSpeed'),
                value: _speed,
                min: 0.1,
                divisions: 9,
                label: '${(_speed * 100).round()} %',
                onChanged: (v) => setState(() => _speed = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text('Positions enregistrées', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        DropdownButtonFormField<PtzPreset>(
          key: ValueKey(('ptzPresets', _presets)),
          initialValue: _preset,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          hint: Text(_presets.isEmpty ? 'Aucune position' : 'Choisir une position'),
          items: [
            for (final p in _presets)
              DropdownMenuItem(
                value: p,
                child: Text(p.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _presets.isEmpty ? null : (p) => setState(() => _preset = p),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 10,
          runSpacing: 8,
          children: [
            TextButton.icon(
              key: const Key('ptzAdd'),
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: const Text('Enregistrer cette position'),
            ),
            FilledButton.icon(
              key: const Key('ptzGoto'),
              onPressed: _busy || _preset == null
                  ? null
                  : () => _run(() => driver.gotoPreset(_preset!), 'Caméra envoyée vers « ${_preset!.name} »'),
              icon: const Icon(Icons.near_me_outlined),
              label: const Text('Aller'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Nom (si la caméra l'accepte) et confirmation d'une nouvelle position.
class _PresetDialog extends StatefulWidget {
  const _PresetDialog({required this.named, required this.suggestion});
  final bool named;
  final String suggestion;

  @override
  State<_PresetDialog> createState() => _PresetDialogState();
}

class _PresetDialogState extends State<_PresetDialog> {
  late final _name = TextEditingController(text: widget.suggestion);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _ok() => Navigator.pop(context, _name.text.trim().isEmpty ? widget.suggestion : _name.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Enregistrer cette position'),
    content: widget.named
        ? TextField(
            key: const Key('ptzName'),
            controller: _name,
            autofocus: true,
            maxLength: 32,
            decoration: const InputDecoration(labelText: 'Nom de la position'),
            onSubmitted: (_) => _ok(),
          )
        : const Text('La position actuelle sera ajoutée. La caméra choisit elle-même son nom.'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      FilledButton(onPressed: _ok, child: const Text('Enregistrer')),
    ],
  );
}

/// Bouton actif tant qu'il est maintenu (souris, doigt, Entrée ou Espace).
class _HoldButton extends StatefulWidget {
  const _HoldButton({super.key, required this.label, required this.icon, required this.onStart, required this.onStop});

  static const double size = 52;

  final String label;
  final IconData icon;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  bool _down = false;
  bool _focused = false;

  void _set(bool down) {
    if (down == _down) return;
    setState(() => _down = down);
    down ? widget.onStart() : widget.onStop();
  }

  /// Lecteur d'écran : pas d'appui maintenu, donc une courte impulsion.
  Future<void> _pulse() async {
    _set(true);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mounted) _set(false);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    if (e is KeyDownEvent) _set(true);
    if (e is KeyUpEvent) _set(false);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(3),
    child: Semantics(
      button: true,
      label: widget.label,
      onTap: _pulse,
      child: Focus(
        onKeyEvent: _key,
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (!f) _set(false);
        },
        child: Listener(
          onPointerDown: (_) => _set(true),
          onPointerUp: (_) => _set(false),
          onPointerCancel: (_) => _set(false),
          child: RawGestureDetector(
            // Prend le geste tout de suite, sinon la liste défilerait sous le doigt.
            gestures: {
              EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                width: _HoldButton.size,
                height: _HoldButton.size,
                decoration: BoxDecoration(
                  color: _down ? DashTheme.green : DashTheme.greenTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _focused ? DashTheme.greenDark : Colors.transparent, width: 2),
                ),
                child: Icon(widget.icon, size: 28, color: _down ? Colors.white : DashTheme.greenDark),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
