import 'package:flutter_test/flutter_test.dart';
import 'package:odoo_handheld/services/auth_service.dart';
import 'package:odoo_handheld/main.dart';

void main() {
  testWidgets('shows login screen when session is closed', (WidgetTester tester) async {
    await tester.pumpWidget(MyApp(authService: AuthService(), isLoggedIn: false));

    expect(find.text('Iniciar Sesión'), findsOneWidget);
  });
}
