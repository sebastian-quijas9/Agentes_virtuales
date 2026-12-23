/// El servicio de IA y el personaje tienen ciclos de vida independientes.
enum WorkState {
  idle,
  researching,
  designing,
  writing,
  coding,
  testing,
  deploying,
  done,
  blocked,
  error;

  String get label => switch (this) {
        idle => 'Sin tarea activa',
        researching => 'Investigando',
        designing => 'Diseñando',
        writing => 'Redactando',
        coding => 'Programando',
        testing => 'Comprobando resultados',
        deploying => 'Preparando despliegue',
        done => 'Completado',
        blocked => 'Bloqueado',
        error => 'Error',
      };

  bool get isActive => switch (this) {
        researching ||
        designing ||
        writing ||
        coding ||
        testing ||
        deploying =>
          true,
        _ => false,
      };
}

enum SocialState {
  idle,
  coffee,
  chatting,
  resting,
  dancing,
  celebrating,
  hugging,
  kissing;

  String get label => switch (this) {
        idle => 'Disponible',
        coffee => 'Tomando café',
        chatting => 'Socializando',
        resting => 'Descansando',
        dancing => 'Bailando',
        celebrating => 'Celebrando',
        hugging => 'Abrazando',
        kissing => 'Beso breve',
      };
}

enum ShiftState {
  onDuty,
  freeDay;

  String get code => this == onDuty ? 'ON_DUTY' : 'FREE_DAY';
  String get label => this == onDuty ? 'Turno laboral' : 'Día libre';
}

enum VisualState {
  idle,
  walking,
  working,
  sitting,
  resting,
  drinking,
  dancing;

  String get label => switch (this) {
        idle => 'En espera',
        walking => 'Caminando',
        working => 'En su puesto',
        sitting => 'Sentado',
        resting => 'En descanso',
        drinking => 'Tomando café',
        dancing => 'Bailando',
      };
}
