# (Re)generate the *.g.dart files
flutter pub get
dart run build_runner build --delete-conflicting-outputs
