import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/api/auth_service.dart';
import 'core/storage/secure_token_store.dart';

void main() => runApp(App(auth: AuthService(store: SecureTokenStore())));
