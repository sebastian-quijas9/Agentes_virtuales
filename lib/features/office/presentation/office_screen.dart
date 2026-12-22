import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../agents/data/mock_agent_repository.dart';
import '../../agents/presentation/agent_detail_sheet.dart';
import '../game/nexus_office_game.dart';

/// La UI es Flutter; el escenario, las coordenadas y la cámara son Flame.
class OfficeScreen extends StatefulWidget {
  const OfficeScreen({super.key});

  @override
  State<OfficeScreen> createState() => _OfficeScreenState();
}

class _OfficeScreenState extends State<OfficeScreen> {
  late final NexusOfficeGame _game;
  Size _viewport = Size.zero;
  Offset _previousFocal = Offset.zero;
  double _gestureStartZoom = 1;

  @override
  void initState() {
    super.initState();
    _game = NexusOfficeGame(agents: MockAgentRepository.agents);
  }

  @override
  void dispose() {
    _game.pauseEngine();
    super.dispose();
  }

  void _scaleStart(ScaleStartDetails details) {
    _gestureStartZoom = _game.currentZoom;
    _previousFocal = details.localFocalPoint;
  }

  void _scaleUpdate(ScaleUpdateDetails details) {
    final delta = details.localFocalPoint - _previousFocal;
    _game.panBy(delta);
    if (details.pointerCount > 1) {
      _game.zoomAt(_gestureStartZoom * details.scale, details.localFocalPoint);
    }
    _previousFocal = details.localFocalPoint;
  }

  void _handleTap(TapUpDetails details) {
    final agent = _game.agentAt(details.localPosition);
    if (agent == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: const Color(0xFF172836),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AgentDetailSheet(agent: agent),
    );
  }

  void _showLocations() {
    const locations = <(String, double, double)>[
      ('Dirección', 9, 8),
      ('Reuniones', 24, 8),
      ('Investigación', 39, 8),
      ('Diseño', 9, 22),
      ('Redacción', 24, 22),
      ('Desarrollo', 39, 22),
      ('QA', 9, 36),
      ('Operaciones', 24, 36),
      ('Cafetería', 39, 36),
      ('Lounge', 53, 12),
      ('NEXUS Club', 54, 33),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF182936),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('IR A UN DEPARTAMENTO',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, letterSpacing: 1.2)),
              const SizedBox(height: 15),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final area in locations)
                    ActionChip(
                      label: Text(area.$1),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _game.focusOnTile(area.$2, area.$3, zoom: 0.72);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF152732),
      body: LayoutBuilder(builder: (context, constraints) {
        _viewport = Size(constraints.maxWidth, constraints.maxHeight);
        _game.updateViewport(_viewport);
        return Stack(children: [
          Positioned.fill(
            child: ClipRect(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: _scaleStart,
                onScaleUpdate: _scaleUpdate,
                onTapUp: _handleTap,
                child: GameWidget(game: _game),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 150,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xB3152732), Color(0x00152732)],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: IgnorePointer(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFB9D4C3),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.apartment_rounded,
                          color: Color(0xFF25433F), size: 25),
                    ),
                    const SizedBox(width: 11),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('NEXUS',
                            style: TextStyle(
                              color: Color(0xFFF3F1E7),
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 3,
                            )),
                        Text('W O R K S P A C E',
                            style: TextStyle(
                              color: Color(0xFFB9CDC4),
                              fontSize: 9,
                            )),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      margin: const EdgeInsets.only(top: 5),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xDC223E46),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0x337FA998)),
                      ),
                      child: Text(
                          '${MockAgentRepository.agents.length} agentes',
                          style: const TextStyle(
                              fontSize: 11, color: Color(0xFFD4E5D9))),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xF2233E46),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0x5577978D)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33081219),
                          blurRadius: 24,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                    child: IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          fixedSize: const Size(42, 44),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: const Color(0xFFDEE8DE),
                        ),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Alejar',
                          onPressed: () => _game.zoomBy(1 / 1.3),
                          icon: const Icon(Icons.remove),
                        ),
                        IconButton(
                          tooltip: 'Acercar',
                          onPressed: () => _game.zoomBy(1.3),
                          icon: const Icon(Icons.add),
                        ),
                        IconButton(
                          tooltip: 'Recentrar',
                          onPressed: _game.resetCamera,
                          icon: const Icon(Icons.center_focus_strong),
                        ),
                        IconButton(
                          tooltip: 'Mover ATLAS',
                          onPressed: _game.toggleAtlasWalk,
                          icon: const Icon(Icons.directions_walk),
                        ),
                        const SizedBox(width: 3),
                        FilledButton.icon(
                          onPressed: _showLocations,
                          icon: const Icon(Icons.map_outlined, size: 17),
                          label: const Text('Áreas'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFB9D4C3),
                            foregroundColor: const Color(0xFF25433F),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 9),
                  const IgnorePointer(
                    child: Text('Arrastra para explorar · Toca un agente',
                        style: TextStyle(
                          color: Color(0xFFC7D6CD),
                          fontSize: 10,
                          shadows: [
                            Shadow(blurRadius: 6, color: Colors.black87)
                          ],
                        )),
                  ),
                ]),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}
