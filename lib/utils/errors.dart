import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:swipetunes/services/deezer_service.dart';
import 'package:swipetunes/services/google_auth_service.dart';
import 'package:swipetunes/services/recommendation_engine.dart';
import 'package:swipetunes/services/youtube_data_service.dart';

/// Turns any error into a sentence that's safe to show the user.
String describeError(Object error) {
  if (error is YouTubeApiException) {
    return error.friendlyMessage;
  }
  if (error is GoogleAuthException) {
    return error.message;
  }
  if (error is DeezerException) {
    return error.message;
  }
  if (error is RecommendationException) {
    return error.message;
  }
  if (error is SocketException || error is http.ClientException) {
    return 'No network connection. Check your internet and try again.';
  }
  if (error is TimeoutException) {
    return 'The request timed out. Try again.';
  }
  return 'Something went wrong: $error';
}
