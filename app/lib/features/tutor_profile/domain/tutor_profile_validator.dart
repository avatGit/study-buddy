class TutorProfileValidator {
  static String? displayName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 'Saisis ton nom affiché.';
    if (trimmed.length > 120) {
      return 'Le nom ne peut pas dépasser 120 caractères.';
    }
    return null;
  }

  static String? bio(String value) => value.trim().length > 5000
      ? 'La biographie ne peut pas dépasser 5 000 caractères.'
      : null;

  static String? interval(String start, String end) {
    final timePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
    if (!timePattern.hasMatch(start) || !timePattern.hasMatch(end)) {
      return 'Utilise le format HH:mm.';
    }
    if (start.compareTo(end) >= 0) return 'La fin doit être après le début.';
    return null;
  }
}
