import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../agents/data/mock_agent_repository.dart';
import '../../agents/domain/agent_profile.dart';
import '../../agents/presentation/agent_detail_sheet.dart';
import '../../tasks/domain/agent_task.dart';
import '../data/office_layout_store.dart';
import '../game/nexus_office_game.dart';
import '../game/three_d/office_scene.dart';
import 'simulation_controls.dart';
import '../../social/presentation/agent_relationships_section.dart';

class OfficeScreen extends StatefulWidget {
  const OfficeScreen(
      {super.key,
      this.layoutStore,
      this.taskRepository,
      this.autoStartSimulation = true});
  final OfficeLayoutStore? layoutStore;
  final AgentTaskRepository? taskRepository;
  final bool autoStartSimulation;

  @override
  State<OfficeScreen> createState() => _OfficeScreenState();
}

class _OfficeScreenState extends State<OfficeScreen> {
  late final NexusOfficeGame _game;
  Offset _previous = Offset.zero;
  double _previousScale = 1, _previousRotation = 0;
  int _pointerCount = 0;

  @override
  void initState() {
    super.initState();
    _game = NexusOfficeGame(
        agents: MockAgentRepository.agents,
        layoutStore: widget.layoutStore,
        taskRepository: widget.taskRepository,
        autoStartSimulation: widget.autoStartSimulation);
  }

  @override
  void dispose() {
    _game.release();
    super.dispose();
  }

  void _scaleStart(ScaleStartDetails details) {
    _previous = details.localFocalPoint;
    _previousScale = 1;
    _previousRotation = 0;
    _pointerCount = details.pointerCount;
  }

  void _scaleUpdate(ScaleUpdateDetails details) {
    final point = details.localFocalPoint;
    final scale =
        details.scale.isFinite && details.scale > 0 ? details.scale : 1.0;
    final rotation =
        details.rotation.isFinite ? details.rotation : _previousRotation;
    if (_pointerCount != details.pointerCount) {
      // Añadir o retirar un dedo cambia el centro del gesto: tomar una nueva
      // referencia evita convertir ese cambio en un salto de cámara.
      _previous = point;
      _previousScale = scale;
      _previousRotation = rotation;
      _pointerCount = details.pointerCount;
      return;
    }
    // Dos dedos y los gestos de trackpad comparten desplazamiento y zoom.
    if (details.pointerCount != 1) {
      _game.setDistance(_game.camera3d.distance * _previousScale / scale);
      final turn =
          (rotation - _previousRotation + math.pi) % (math.pi * 2) - math.pi;
      _game.camera3d.yaw -= turn;
      _game.panBetween(_previous, point);
    } else if (HardwareKeyboard.instance.isShiftPressed) {
      _game.panBetween(_previous, point);
    } else {
      _game.orbitBy(point - _previous);
    }
    _previous = point;
    _previousScale = scale;
    _previousRotation = rotation;
  }

  void _tap(TapUpDetails details) {
    final agent = _game.agentAt(details.localPosition);
    if (agent != null) _showAgent(agent);
  }

  void _showAgent(AgentProfile agent) {
    final runtime =
        _game.scene.agents.firstWhere((a) => a.profile.id == agent.id);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C313E),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => ValueListenableBuilder<int>(
        valueListenable: _game.changes,
        builder: (context, value, child) => AgentDetailSheet(
          agent: agent,
          routine: _game.simulation.routines.statusFor(agent.id),
          task: _game.simulation.tasks.taskForAgent(agent.id),
          visualState: runtime.visualState,
          socialState: runtime.socialState,
          inTransit: runtime.walking,
          inClub: runtime.inClub,
          interactionLabel: runtime.waitingForTraffic
              ? 'Esperando para dejar paso'
              : runtime.interactionLabel,
          workstationLabel: _game.interactions.workstationFor(agent.id)?.label,
          relationshipsSection: AgentRelationshipsSection(
              agent: agent,
              agents: _game.scene.agents.map((a) => a.profile).toList(),
              relationships:
                  _game.simulation.social?.relationshipsFor(agent.id) ?? [],
              events: _game.simulation.social?.eventsFor(agent.id) ?? [],
              energy: _game.simulation.social?.energyFor(agent.id) ??
                  agent.traits.socialEnergy,
              currentInteraction: runtime.socialInteraction,
              onCancel: () => _game.cancelSocialInteraction(agent.id)),
          onClubActivity: (activity) {
            _game.sendToClub(agent.id, activity: activity);
          },
          destinationName: runtime.destinationName,
          location:
              _game.navigation.roomAt(runtime.position)?.name ?? 'Pasillo',
          onToggleClub: () {
            Navigator.pop(sheetContext);
            if (runtime.inClub) {
              _game.returnFromClub(agent.id);
            } else {
              _game.sendToClub(agent.id);
            }
          },
        ),
      ),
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
              const SizedBox(height: 16),
              const Divider(),
              ValueListenableBuilder<int>(
                  valueListenable: _game.changes,
                  builder: (context, value, child) => SimulationControls(
                        simulation: _game.simulation,
                        agents:
                            _game.scene.agents.map((a) => a.profile).toList(),
                        onRunningChanged: _game.setSimulationRunning,
                        onFreeDayChanged: _game.setAgentFreeDay,
                        onHourSelected: _game.setSimulatedHour,
                        onInspectAgent: (id) {
                          Navigator.pop(sheetContext);
                          _showAgent(_game.scene.agents
                              .firstWhere((a) => a.profile.id == id)
                              .profile);
                        },
                      )),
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
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              viewPadding: MediaQuery.paddingOf(context));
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
                Text('SGQ',
                    style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.4)),
                Text('WORKSPACE',
                    style: TextStyle(
                        fontSize: 8,
                        letterSpacing: 1.6,
                        color: Color(0xFFB9CDC4))),
              ])),
          IconButton(
            tooltip: 'Recentrar cámara',
            onPressed: _game.resetCamera,
            icon: const Icon(Icons.center_focus_strong_rounded, size: 22),
          ),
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
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
      decoration: BoxDecoration(
          color: const Color(0xF2233D46),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x556F978A)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x33081219), blurRadius: 22, offset: Offset(0, 8))
          ]),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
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
        const Tooltip(
          message:
              'En computadora: Mayús + arrastrar para mover y rueda para acercar.',
          child: Text('Arrastra: girar · 2 dedos: mover y zoom',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, color: Color(0xFFBCD2C6))),
        ),
      ]),
    );
  }
}
