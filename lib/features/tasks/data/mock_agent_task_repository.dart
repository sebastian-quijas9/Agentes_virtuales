import '../../agents/domain/agent_states.dart';
import '../domain/agent_task.dart';

class MockAgentTaskRepository implements AgentTaskRepository {
  const MockAgentTaskRepository();

  @override
  Future<List<AgentTask>> getTasks() async => seedTasks();

  static List<AgentTask> seedTasks() {
    final created = DateTime(2026, 1, 5, 9, 55);
    AgentTask task(String agent, String project, String title,
            WorkState activity, List<String> steps) =>
        AgentTask.create(
          id: 'mock-$agent-001',
          assignedAgentId: agent,
          project: project,
          title: title,
          activity: activity,
          createdAt: created,
          description:
              'Ejercicio local de demostración. No consulta fuentes, genera '
              'contenido ni ejecuta herramientas reales.',
          steps: [
            for (var i = 0; i < steps.length; i++)
              AgentTaskStep(id: '$agent-step-${i + 1}', title: steps[i])
          ],
        );
    return [
      task(
          'atlas',
          'NEXUS MEDIA',
          'Investigar noticias de inteligencia artificial',
          WorkState.researching, [
        'Revisar fuentes de ejemplo',
        'Organizar temas candidatos',
        'Preparar un resumen simulado'
      ]),
      task('nova', 'NEXUS MEDIA', 'Redactar un artículo de tendencias',
          WorkState.writing, [
        'Preparar la estructura editorial',
        'Simular un primer borrador',
        'Revisar el tono del artículo'
      ]),
      task('byte', 'NEXUS TOOLS', 'Desarrollar una herramienta de cotización',
          WorkState.coding, [
        'Definir componentes de ejemplo',
        'Simular la implementación',
        'Revisar escenarios de uso'
      ]),
      task('echo', 'NEXUS LAB', 'Comprobar los resultados del equipo',
          WorkState.testing, [
        'Preparar casos de prueba de ejemplo',
        'Simular la comprobación',
        'Registrar observaciones simuladas'
      ]),
      task('vision', 'NEXUS MEDIA',
          'Diseñar la presentación de una publicación', WorkState.designing, [
        'Organizar referencias visuales',
        'Simular una propuesta gráfica',
        'Revisar la presentación'
      ]),
      task('ops', 'NEXUS TOOLS', 'Preparar un flujo de despliegue de ejemplo',
          WorkState.deploying, [
        'Revisar un entorno ficticio',
        'Simular un despliegue',
        'Documentar la comprobación'
      ]),
    ];
  }
}
