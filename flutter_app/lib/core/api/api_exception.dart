/// Carries the backend error code. Only Tamil text is shown to the user.
class ApiException implements Exception {
  const ApiException(this.code, [this.status = 0, this.fields = const {}]);

  final String code;
  final int status;

  /// Names of the fields the server rejected.
  final Set<String> fields;

  bool get endsSession => status == 401 || code == 'ACCOUNT_INACTIVE';

  String get tamilMessage => switch (code) {
        'INVALID_CREDENTIALS' => 'பயனர் பெயர் அல்லது கடவுச்சொல் தவறானது.',
        'UNAUTHENTICATED' =>
          'உங்கள் அமர்வு முடிந்துவிட்டது. மீண்டும் உள்நுழையவும்.',
        'ACCOUNT_INACTIVE' =>
          'இந்தக் கணக்கு முடக்கப்பட்டுள்ளது. நிர்வாகியைத் தொடர்பு கொள்ளவும்.',
        'TOO_MANY_ATTEMPTS' ||
        'TOO_MANY_REQUESTS' =>
          'பல முறை முயற்சித்துள்ளீர்கள். சிறிது நேரம் கழித்து முயற்சிக்கவும்.',
        'VALIDATION_FAILED' => 'உள்ளிட்ட விவரங்களைச் சரிபார்க்கவும்.',
        'FORBIDDEN' => 'இதற்கு உங்களுக்கு அனுமதி இல்லை.',
        'PASSWORD_CHANGE_REQUIRED' => 'முதலில் கடவுச்சொல்லை மாற்ற வேண்டும்.',
        'NOT_FOUND' =>
          'இந்த நிகழ்வு கிடைக்கவில்லை. அது ரத்து செய்யப்பட்டிருக்கலாம்.',
        'PDF_NOT_FOUND' => 'சேமித்த PDF இல்லை. முதலில் PDF உருவாக்கவும்.',
        'PDF_IS_CURRENT' => 'சமீபத்திய PDF-ஐ நீக்க முடியாது.',
        'FILE_TOO_LARGE' => 'PDF கோப்பு மிகப் பெரியது.',
        'PDF_INTEGRITY_ERROR' =>
          'சேமித்த PDF சேதமடைந்துள்ளது. மீண்டும் உருவாக்கவும்.',
        'USERNAME_TAKEN' => 'இந்தப் பயனர் பெயர் ஏற்கனவே பயன்பாட்டில் உள்ளது.',
        'DUPLICATE_NAME' => 'இந்த உணவு ஏற்கனவே பட்டியலில் உள்ளது.',
        'CANNOT_CHANGE_SELF' => 'உங்கள் சொந்தக் கணக்கில் இதைச் செய்ய முடியாது.',
        'ALREADY_HANDLED' => 'இந்தக் கோரிக்கை ஏற்கனவே கையாளப்பட்டது.',
        'VERSION_CONFLICT' => 'இந்த நிகழ்வை வேறொருவர் மாற்றியுள்ளார்.',
        'HTTPS_REQUIRED' => 'பாதுகாப்பான (HTTPS) இணைப்பு தேவை.',
        'NETWORK' =>
          'சேவையகத்துடன் இணைக்க முடியவில்லை. இணைய இணைப்பைச் சரிபார்க்கவும்.',
        'STORAGE' => 'கைபேசியில் அமர்வைச் சேமிக்க முடியவில்லை.',
        _ => 'சேவையகத்தில் பிழை ஏற்பட்டது. மீண்டும் முயற்சிக்கவும்.',
      };
}
