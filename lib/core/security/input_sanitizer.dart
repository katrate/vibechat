class InputSanitizer {
  static final _alphanumeric = RegExp(r'^[a-zA-Z0-9_]+$');
  static final _searchSafe = RegExp(r'^[a-zA-Z0-9_#*]+$');
  static final _uuidRegex = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

  static const int maxSearchLength = 50;
  static const int maxUsernameLength = 24;
  static const int maxEmailLength = 254;

  static String sanitizeSearchQuery(String query) {
    if (query.length > maxSearchLength) {
      query = query.substring(0, maxSearchLength);
    }
    return query.replaceAll(RegExp(r'[^a-zA-Z0-9_#*]'), '');
  }

  static String? validateSearchQuery(String query) {
    if (query.isEmpty) return 'Query cannot be empty';
    if (query.length > maxSearchLength) return 'Query too long';
    if (!_searchSafe.hasMatch(query)) return 'Query contains invalid characters';
    return null;
  }

  static bool isValidUuid(String value) {
    return _uuidRegex.hasMatch(value);
  }

  static bool isSafeForFilter(String value) {
    return _alphanumeric.hasMatch(value) || _uuidRegex.hasMatch(value);
  }

  static String sanitizeUsername(String username) {
    if (username.length > maxUsernameLength) {
      username = username.substring(0, maxUsernameLength);
    }
    return username.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
  }

  static String? validateUsername(String username) {
    if (username.isEmpty) return 'Username cannot be empty';
    if (username.length < 2) return 'Username too short';
    if (username.length > maxUsernameLength) return 'Username too long';
    if (!_alphanumeric.hasMatch(username)) return 'Username can only contain letters, numbers, underscores';
    return null;
  }

  static String? validateEmail(String email) {
    if (email.isEmpty) return 'Email cannot be empty';
    if (email.length > maxEmailLength) return 'Email too long';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Invalid email format';
    }
    return null;
  }
}
