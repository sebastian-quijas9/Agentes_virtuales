/// Rasgos de personajes ficticios, normalizados entre cero y uno.
class AgentPersonality {
  const AgentPersonality(
      {this.sociability = .5,
      this.socialEnergy = .6,
      this.shyness = .4,
      this.creativity = .5,
      this.humor = .5,
      this.romanticism = .3})
      : assert(sociability >= 0 && sociability <= 1),
        assert(socialEnergy >= 0 && socialEnergy <= 1),
        assert(shyness >= 0 && shyness <= 1),
        assert(creativity >= 0 && creativity <= 1),
        assert(humor >= 0 && humor <= 1),
        assert(romanticism >= 0 && romanticism <= 1);
  final double sociability,
      socialEnergy,
      shyness,
      creativity,
      humor,
      romanticism;

  double compatibilityWith(AgentPersonality other) =>
      ((1 - (creativity - other.creativity).abs()) * .35 +
              (1 - (humor - other.humor).abs()) * .30 +
              (1 - (socialEnergy - other.socialEnergy).abs()) * .15 +
              (1 - (sociability - other.sociability).abs()) * .20)
          .clamp(0.0, 1.0);

  double get invitationChance =>
      (.25 + sociability * .55 - shyness * .15).clamp(.05, .95);
}
