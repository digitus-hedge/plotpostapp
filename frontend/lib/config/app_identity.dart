/// PlotPost's app ID: the Android `applicationId` in
/// android/app/build.gradle(.kts) (the same ID the Play Store shows).
///
/// YouTube requires apps that show its player to say which app they are.
/// The players in the feed load from `https://<this ID>`, which tells
/// YouTube (and Facebook and Instagram) who is showing the video.
///
/// If your applicationId is different, change the default below, or build
/// with --dart-define=APP_ID=<your id>.
const String plotPostAppId = String.fromEnvironment(
  'APP_ID',
  defaultValue: 'digitus.com.plotpost',
);

/// The address the players load from (the YouTube "Referer").
const String plotPostPlayerOrigin = 'https://$plotPostAppId';
