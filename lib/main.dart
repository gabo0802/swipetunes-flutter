import 'package:material_ui/material_ui.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:swipetunes/app_controllers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // just_audio has no native Windows/Linux backend; media_kit provides one.
  JustAudioMediaKit.ensureInitialized(windows: true, linux: true);

  runApp(SwipeTunesRoot(controllers: AppControllers.production()));
}
