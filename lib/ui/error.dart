import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../translations.i18n.dart';
import 'theme/look.dart';

int counter = 0;

class ErrorScreen extends StatefulWidget {
  final String? message;
  const ErrorScreen({this.message, super.key});

  @override
  _ErrorScreenState createState() => _ErrorScreenState();
}

class _ErrorScreenState extends State<ErrorScreen> {
  bool checkArl = false;

  @override
  void initState() {
    Connectivity().checkConnectivity().then((connectivity) {
      if (mounted &&
          connectivity.isNotEmpty &&
          !connectivity.contains(ConnectivityResult.none) &&
          counter > 3) {
        setState(() => checkArl = true);
      }
    });

    counter += 1;
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: c.error.withValues(alpha: .16),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.cloud_off_rounded, size: 40, color: c.error),
            ),
            const SizedBox(height: 18),
            Text(
              widget.message ??
                  'Please check your connection and try again later...'.i18n,
              textAlign: TextAlign.center,
              style: context.texts.titleMedium,
            ),
            if (checkArl)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Your ARL might be expired, try logging out and logging back in using new ARL or browser.'
                      .i18n,
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall!.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
