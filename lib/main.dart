import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'ui/start.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final f in ['Baloo2', 'Figtree']) {
      yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/$f-OFL.txt'));
    }
  });
  runApp(IntervalApp(AppState(await SharedPreferences.getInstance())));
}

class IntervalApp extends StatelessWidget {
  const IntervalApp(this.state, {super.key});
  final AppState state;

  @override
  Widget build(BuildContext context) => Scope(
    state: state,
    child: Builder(
      builder: (context) {
        final app = Scope.of(context);
        final dim = app.isDim;
        return MaterialApp(
          title: 'Interval',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(dim: dim, accent: app.info?.accent ?? 0),
          builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: (dim ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            ),
            child: child!,
          ),
          home: const StartPage(),
        );
      },
    ),
  );
}
