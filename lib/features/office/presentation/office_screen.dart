import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../agents/data/mock_agent_repository.dart';
import '../../agents/domain/agent_profile.dart';
import '../../agents/presentation/agent_detail_sheet.dart';
import '../data/office_layout_store.dart';
import '../game/nexus_office_game.dart';
import '../game/three_d/office_scene.dart';

class OfficeScreen extends StatefulWidget {
  const OfficeScreen({super.key, this.layoutStore});
  final OfficeLayoutStore? layoutStore;

  @override
  State<OfficeScreen> createState() => _OfficeScreenState();
}

class _OfficeScreenState extends State<OfficeScreen> {
  late final NexusOfficeGame _game;
  Offset _previous = Offset.zero;
  double _startDistance = 29, _startYaw = .78;
  bool _draggingFurniture = false;

  @override
  void initState() {
    super.initState();
    _game = NexusOfficeGame(
        agents: MockAgentRepository.agents, layoutStore: widget.layoutStore);
  }

  @override
  void dispose() {
    _game.release();
    super.dispose();
  }

  void _scaleStart(ScaleStartDetails details) {
    _previous = details.localFocalPoint;
    _startDistance = _game.camera3d.distance;
    _startYaw = _game.camera3d.yaw;
    if (_game.interaction == OfficeInteraction.furnish &&
        details.pointerCount < 2) {
      _game.beginFurnitureDrag(_previous);
      _draggingFurniture = _game.selected != null;
    }
  }

  void _scaleUpdate(ScaleUpdateDetails details) {
    final point = details.localFocalPoint;
    if (details.pointerCount > 1) {
      if (_draggingFurniture) {
        _game.endFurnitureDrag();
        _draggingFurniture = false;
      }
      _game.panBetween(_previous, point);
      _game.setDistance(_startDistance / math.max(.1, details.scale));
      _game.camera3d.yaw = _startYaw - details.rotation;
    } else if (_draggingFurniture) {
      _game.dragFurnitureTo(point);
    } else if (_game.interaction == OfficeInteraction.orbit) {
      _game.orbitBy(point - _previous);
    } else {
      _game.panBetween(_previous, point);
    }
    _previous = point;
  }

  void _tap(TapUpDetails details) {
    if (_game.interaction == OfficeInteraction.furnish) {
      _game.selectAt(details.localPosition);
      return;
    }
    final agent = _game.agentAt(details.localPosition);
    if (agent != null) _showAgent(agent);
  }

  void _showAgent(AgentProfile agent) {
    final runtime =
        _game.scene.agents.firstWhere((a) => a.profile.id == agent.id);
    final location = officeRooms
        .where((r) => r.contains(runtime.position.x, runtime.position.z))
        .firstOrNull
        ?.name;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C313E),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => AgentDetailSheet(
          agent: agent,
          isDancing: runtime.dancing,
          location: location,
          onToggleClub: () {
            Navigator.pop(sheetContext);
            if (runtime.dancing) {
              _game.returnFromClub(agent.id);
            } else {
              _game.sendToClub(agent.id);
            }
          }),
    );
  }

  void _showLocations() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF203740),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Explorar la oficina',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 5),
              const Text('Elige un área para acercarte.',
                  style: TextStyle(color: Color(0xFFB7CCC2))),
              const SizedBox(height: 18),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final room in officeRooms)
                  ActionChip(
                      avatar: Icon(
                          room.id == 'club'
                              ? Icons.nightlife_rounded
                              : Icons.meeting_room_outlined,
                          color: room.accent,
                          size: 18),
                      label: Text(room.name),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _game.focusRoom(room);
                      }),
              ]),
              const SizedBox(height: 20),
              const Text('TU EQUIPO',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.8,
                      color: Color(0xFFB7CCC2))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final agent in _game.scene.agents)
                  ActionChip(
                      label: Text(agent.profile.name),
                      avatar: Icon(
                          agent.dancing
                              ? Icons.music_note_rounded
                              : Icons.person_outline_rounded,
                          size: 16),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _showAgent(agent.profile);
                      }),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF152732),
        body: LayoutBuilder(builder: (context, constraints) {
          _game.updateViewport(
              Size(constraints.maxWidth, constraints.maxHeight),
              pixelRatio: MediaQuery.devicePixelRatioOf(context));
          return Stack(children: [
            Positioned.fill(
                child: ClipRect(
                    child: Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  _game.zoomBy(math.exp(-event.scrollDelta.dy * .0015));
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: _scaleStart,
                onScaleUpdate: _scaleUpdate,
                onScaleEnd: (_) {
                  _game.endFurnitureDrag();
                  _draggingFurniture = false;
                },
                onTapUp: _tap,
                onDoubleTap: _game.resetCamera,
                child: GameWidget(
                    game: _game,
                    loadingBuilder: (_) => const Center(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              CircularProgressIndicator(
                                  color: Color(0xFFB7D8C4)),
                              SizedBox(height: 16),
                              Text('Preparando la oficina…'),
                            ]))),
              ),
            ))),
            Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                    child: Container(
                  height: 145,
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xE6152732), Color(0x00152732)])),
                ))),
            ValueListenableBuilder<int>(
              valueListenable: _game.changes,
              builder: (context, value, child) => SafeArea(
                  child: Stack(children: [
                Align(alignment: Alignment.topCenter, child: _header()),
                if (_game.notice != null)
                  Positioned(
                      top: 76,
                      left: 16,
                      right: 16,
                      child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                              color: const Color(0xF13E443C),
                              borderRadius: BorderRadius.circular(12)),
                          child: Row(children: [
                            const Icon(Icons.info_outline,
                                size: 16, color: Color(0xFFE2C69E)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(_game.notice!,
                                    style: const TextStyle(fontSize: 11))),
                            if (_game.saveFailed)
                              TextButton(
                                  onPressed: _game.persistLayout,
                                  child: const Text('Guardar')),
                          ]))),
                Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                          maxWidth: 530,
                          maxHeight: constraints.maxHeight * .55),
                      child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: _controls()),
                    )),
              ])),
            ),
          ]);
        }),
      );

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 10, 0),
        child: Row(children: [
          Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: const Color(0xFFB9D4C3),
                  borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.apartment_rounded,
                  color: Color(0xFF25433F), size: 24)),
          const SizedBox(width: 10),
          const Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Text('NEXUS',
                    style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.4)),
                Text('WORKSPACE / 3D',
                    style: TextStyle(
                        fontSize: 8,
                        letterSpacing: 1.6,
                        color: Color(0xFFB9CDC4))),
              ])),
          TextButton.icon(
              onPressed: () => _game.focusRoom(clubRoom),
              style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFE0CCF7),
                  backgroundColor: const Color(0xE039304C),
                  padding: const EdgeInsets.symmetric(horizontal: 11)),
              icon: const Icon(Icons.equalizer_rounded, size: 18),
              label: Text('Club · ${_game.dancingCount}',
                  style: const TextStyle(fontSize: 11))),
          PopupMenuButton<String>(
              tooltip: 'Opciones de la oficina',
              icon: const Icon(Icons.more_vert, size: 22),
              onSelected: (action) {
                switch (action) {
                  case 'walls':
                    _game.toggleWalls();
                  case 'camera':
                    _game.resetCamera();
                  case 'layout':
                    _game.restoreDefaultLayout();
                  case 'walk':
                    _game.toggleAtlasWalk();
                }
              },
              itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'camera', child: Text('Recentrar cámara')),
                    PopupMenuItem(
                        value: 'walls',
                        child: Text(_game.wallsVisible
                            ? 'Ocultar paredes'
                            : 'Mostrar paredes')),
                    const PopupMenuItem(
                        value: 'walk', child: Text('Mover ATLAS')),
                    const PopupMenuItem(
                        value: 'layout', child: Text('Restaurar distribución')),
                  ]),
        ]),
      );

  Widget _tool(String tooltip, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        style: IconButton.styleFrom(
            minimumSize: const Size(38, 40),
            fixedSize: const Size(38, 40),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: const Color(0xFFDEEBDD)),
      );

  Widget _controls() {
    final editing = _game.interaction == OfficeInteraction.furnish;
    final item = _game.selected;
    final helper = switch (_game.interaction) {
      OfficeInteraction.orbit =>
        'Arrastra para girar · Dos dedos para mover y acercar',
      OfficeInteraction.pan =>
        'Arrastra para desplazarte · Pellizca para acercar',
      OfficeInteraction.furnish => item == null
          ? 'Toca un mueble y arrástralo para acomodarlo'
          : 'Arrastra para mover · Usa los botones para ajustar',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 9),
      decoration: BoxDecoration(
          color: const Color(0xF2233D46),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x556F978A)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x33081219), blurRadius: 22, offset: Offset(0, 8))
          ]),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
            width: double.infinity,
            child: SegmentedButton<OfficeInteraction>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: OfficeInteraction.orbit,
                    icon: Icon(Icons.threed_rotation_rounded, size: 17),
                    label: Text('Girar')),
                ButtonSegment(
                    value: OfficeInteraction.pan,
                    icon: Icon(Icons.pan_tool_outlined, size: 16),
                    label: Text('Mover')),
                ButtonSegment(
                    value: OfficeInteraction.furnish,
                    icon: Icon(Icons.chair_outlined, size: 17),
                    label: Text('Amueblar')),
              ],
              selected: {_game.interaction},
              onSelectionChanged: (values) =>
                  _game.setInteraction(values.first),
              style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: const Color(0xFFB9D4C3),
                  selectedForegroundColor: const Color(0xFF203F3A),
                  foregroundColor: const Color(0xFFCFDDD2),
                  textStyle: const TextStyle(fontSize: 10),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  side: const BorderSide(color: Color(0x447FA497))),
            )),
        if (editing) ...[
          const SizedBox(height: 7),
          Row(children: [
            Expanded(
                child: Text(item?.label ?? 'Selecciona un mueble',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            _tool('Deshacer cambio', Icons.undo_rounded,
                _game.canUndo ? _game.undoLayout : null),
          ]),
          if (item != null)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _tool('Girar mueble 15° a la izquierda', Icons.rotate_left,
                  () => _game.rotateSelected(-math.pi / 12)),
              _tool('Mover mueble a la izquierda', Icons.arrow_back_rounded,
                  () => _game.nudgeSelected(const Offset(-1, 0))),
              _tool('Mover mueble hacia arriba', Icons.arrow_upward_rounded,
                  () => _game.nudgeSelected(const Offset(0, -1))),
              _tool('Mover mueble hacia abajo', Icons.arrow_downward_rounded,
                  () => _game.nudgeSelected(const Offset(0, 1))),
              _tool('Mover mueble a la derecha', Icons.arrow_forward_rounded,
                  () => _game.nudgeSelected(const Offset(1, 0))),
              _tool('Girar mueble 15° a la derecha', Icons.rotate_right,
                  () => _game.rotateSelected()),
            ]),
        ],
        const SizedBox(height: 4),
        Row(children: [
          _tool('Girar cámara a la izquierda', Icons.rotate_left_rounded,
              () => _game.rotateView(-math.pi / 8)),
          _tool('Girar cámara a la derecha', Icons.rotate_right_rounded,
              () => _game.rotateView(math.pi / 8)),
          _tool('Alejar', Icons.remove_rounded, () => _game.zoomBy(1 / 1.2)),
          _tool('Acercar', Icons.add_rounded, () => _game.zoomBy(1.2)),
          const Spacer(),
          FilledButton.icon(
              onPressed: _showLocations,
              icon: const Icon(Icons.map_outlined, size: 17),
              label: const Text('Áreas', style: TextStyle(fontSize: 12)),
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB9D4C3),
                  foregroundColor: const Color(0xFF25433F),
                  padding: const EdgeInsets.symmetric(horizontal: 13))),
        ]),
        const SizedBox(height: 3),
        Text(_game.placementBlocked ? 'Ese espacio está ocupado' : helper,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 9,
                color: _game.placementBlocked
                    ? const Color(0xFFE9BA9B)
                    : const Color(0xFFBCD2C6))),
        if (editing)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  _game.saving
                      ? 'Guardando…'
                      : _game.saveFailed
                          ? 'Sin guardar'
                          : 'Distribución guardada en este dispositivo',
                  style: TextStyle(
                      fontSize: 8,
                      color: _game.saveFailed
                          ? const Color(0xFFE9BA9B)
                          : const Color(0xFF91B6A5)))),
      ]),
    );
  }
}
