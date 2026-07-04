class PasswordValidator {
  static const int minLength = 8;
  static const int maxLength = 128;

  static String? validate(String password) {
    if (password.isEmpty) {
      return 'Password cannot be empty';
    }
    if (password.length < minLength) {
      return 'Password must be at least $minLength characters';
    }
    if (password.length > maxLength) {
      return 'Password must be at most $maxLength characters';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(password)) {
      return 'Password must contain at least one letter';
    }
    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Password must contain at least one number';
    }
    return null;
  }
}
