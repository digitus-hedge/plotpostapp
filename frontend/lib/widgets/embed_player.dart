import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../config/app_identity.dart';
import '../services/feed_videos.dart';
import '../services/link_resolver.dart';
import '../utils/video_links.dart';
import 'property_image.dart';

/// A YouTube, Facebook or Instagram post shown with that site's own
/// official player, inside the card.
///
/// - It loads only when it's the post most on screen (see [FeedVideos]),
///   and lets go when it scrolls away, so at most one player is ever open.
/// - YouTube and Facebook videos start silently and pause when another
///   video takes over, a screen opens on top, or the app goes to the
///   background. People use the player's own buttons for sound and
///   full screen.
/// - Instagram doesn't let other apps start its videos: its post shows,
///   and people tap play inside it.
/// - Nothing is drawn on top of the player (YouTube's rules), and links
///   inside it open in the site's app or the browser.
///
/// Until it loads, and if the site won't play the video here, the cover
/// picture shows with a "Watch on YouTube" (etc.) button.
class EmbedPlayer extends StatefulWidget {
  const EmbedPlayer({
    super.key,
    required this.embed,
    required this.cover,
    required this.fallback,
    required this.onOpenOriginal,
  });

  final VideoEmbed embed;

  /// The picture shown before the player loads (YouTube's still frame), if any.
  final String? cover;

  /// Shown when there's no cover picture.
  final Widget fallback;

  /// Opens the post in its site's app ("Watch on Instagram").
  final VoidCallback onOpenOriginal;

  @override
  State<EmbedPlayer> createState() => _EmbedPlayerState();
}

class _EmbedPlayerState extends State<EmbedPlayer> {
  final FeedVideos _feed = FeedVideos.instance;
  late final Key _detectorKey = UniqueKey();

  WebViewController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _playing = false; // allowed to play now
  double _visibleFraction = 0;
  double? _contentHeight; // Facebook and Instagram report their height
  Timer? _readyTimer;

  ValueListenable<bool>? _tickerMode;
  bool _screenShown = true;

  bool get _isActive => _screenShown && identical(_feed.active, this);
  // Only YouTube and Facebook let the app start and pause their videos;
  // on the other sites people tap play inside the post.
  bool get _controlsPlayback => widget.embed.kind == EmbedKind.youtube;

  // Facebook share links are turned into the video's real address first.
  String? _facebookUrl;
  bool _resolving = false;

  String get _embedUrl => widget.embed.kind == EmbedKind.facebook
      ? (_facebookUrl ?? widget.embed.url)
      : widget.embed.url;

  bool get _isTall =>
      widget.embed.isTall || (_facebookUrl?.contains('/reel') ?? false);

  // Posts (Instagram, X, LinkedIn, Threads) sit on white; players on black.
  bool get _whitePage => const {
    EmbedKind.instagram,
    EmbedKind.x,
    EmbedKind.linkedin,
    EmbedKind.threads,
  }.contains(widget.embed.kind);

  // Players in a frame can't report their height, so they keep a set shape.
  bool get _fixedHeight => const {
    EmbedKind.youtube,
    EmbedKind.facebook,
    EmbedKind.linkedin,
    EmbedKind.vimeo,
    EmbedKind.dailymotion,
    EmbedKind.tiktok,
  }.contains(widget.embed.kind);

  @override
  void initState() {
    super.initState();
    _feed.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerMode = TickerMode.getNotifier(context);
    if (!identical(tickerMode, _tickerMode)) {
      _tickerMode?.removeListener(_onScreenShownChanged);
      _tickerMode = tickerMode..addListener(_onScreenShownChanged);
      _onScreenShownChanged();
    }
  }

  void _onScreenShownChanged() {
    final shown = _tickerMode?.value ?? true;
    if (shown == _screenShown) return;
    _screenShown = shown;
    // This is told in the middle of a rebuild (a screen opening on top), so
    // play or pause just after the frame instead.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _feed.report(this, _screenShown ? _visibleFraction : 0);
      _sync();
    });
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    if (!mounted) return;
    _visibleFraction = info.visibleFraction;
    _feed.report(this, _screenShown ? _visibleFraction : 0);
    if (_visibleFraction == 0) _release();
    _sync();
  }

  /// Loads the player the first time it's the post most on screen, then
  /// plays or pauses it as others take over.
  void _sync() {
    if (!mounted) return;
    final active = _isActive;
    if (active != _playing) setState(() => _playing = active);
    if (active && _controller == null && !_failed) _load();
    final controller = _controller;
    if (controller == null || !_ready || !_controlsPlayback) return;
    controller
        .runJavaScript(active ? 'plotpostPlay()' : 'plotpostPause()')
        .catchError((_) {});
  }

  void _load() {
    if (widget.embed.kind == EmbedKind.facebook &&
        _facebookUrl == null &&
        isFacebookShareLink(widget.embed.url)) {
      if (_resolving) return;
      _resolving = true;
      resolveFacebookLink(widget.embed.url).then((url) {
        if (!mounted) return;
        _resolving = false;
        setState(() => _facebookUrl = url);
        _sync();
      });
      return;
    }
    final width = (context.size?.width ?? MediaQuery.sizeOf(context).width)
        .round();
    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }
    final controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'PlotPost',
        onMessageReceived: (message) => _onMessage(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigation,
          onPageFinished: (_) {
            if (widget.embed.kind == EmbedKind.instagram) {
              _controller?.runJavaScript(_instagramCropJs).catchError((_) {});
            }
          },
        ),
      );
    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      // So the player can start silently once it's on screen.
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    if (widget.embed.kind == EmbedKind.instagram) {
      // Instagram's embed page itself (not inside a frame), so the page can
      // be cropped to just the photo or video, without its header and footer.
      controller.loadRequest(Uri.parse(_instagramEmbedUrl));
    } else {
      controller.loadHtmlString(_html(width), baseUrl: '$plotPostPlayerOrigin/');
    }
    setState(() {
      _controller = controller;
      _ready = false;
    });
    // A site that never answers (blocked, offline, a private post).
    _readyTimer?.cancel();
    _readyTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && !_ready) _fail();
    });
  }

  void _release() {
    _readyTimer?.cancel();
    final controller = _controller;
    if (controller == null) return;
    // Stop any sound before the player goes.
    controller.loadRequest(Uri.parse('about:blank')).catchError((_) {});
    setState(() {
      _controller = null;
      _ready = false;
    });
  }

  void _fail() {
    _readyTimer?.cancel();
    setState(() {
      _failed = true;
      _controller = null;
      _ready = false;
    });
  }

  void _onMessage(String message) {
    if (!mounted) return;
    if (message == 'ready') {
      _readyTimer?.cancel();
      if (!_ready) setState(() => _ready = true);
      _sync();
    } else if (message.startsWith('height:')) {
      final height = double.tryParse(message.substring(7));
      if (height != null &&
          height > 50 &&
          (height - (_contentHeight ?? 0)).abs() > 4) {
        setState(() => _contentHeight = height);
      }
    } else if (message.startsWith('error:')) {
      // YouTube 101/150: the owner doesn't allow playing elsewhere.
      _fail();
    }
  }

  /// The player's page stays; anything else people tap (the channel, "View
  /// on Instagram") opens in that site's app or the browser.
  NavigationDecision _onNavigation(NavigationRequest request) {
    final url = request.url;
    if (!request.isMainFrame ||
        url.startsWith(plotPostPlayerOrigin) ||
        url.startsWith('about:') ||
        url.startsWith('data:')) {
      return NavigationDecision.navigate;
    }
    // Instagram's embed page loads in the player; other Instagram links open
    // in the app.
    if (widget.embed.kind == EmbedKind.instagram) {
      final uri = Uri.tryParse(url);
      if (uri != null &&
          uri.host.endsWith('instagram.com') &&
          uri.path.contains('/embed')) {
        return NavigationDecision.navigate;
      }
    }
    final uri = Uri.tryParse(url);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      ).catchError((_) => false);
    }
    return NavigationDecision.prevent;
  }

  // ----------------------------------------------------------- the pages

  static String _attr(String value) =>
      const HtmlEscape(HtmlEscapeMode.attribute).convert(value);

  String _html(int width) {
    final embed = widget.embed;
    switch (embed.kind) {
      case EmbedKind.youtube:
        return _youtubeHtml(embed.youtubeId!);
      case EmbedKind.facebook:
        return _frameHtml(_facebookFrameUrl(width));
      case EmbedKind.instagram:
        return ''; // loaded straight from Instagram, see _load
      case EmbedKind.x:
        return _xHtml(embed.url, width);
      case EmbedKind.linkedin:
        return _frameHtml(embed.url, background: '#fff');
      case EmbedKind.vimeo:
      case EmbedKind.dailymotion:
      case EmbedKind.tiktok:
        return _frameHtml(embed.url);
      case EmbedKind.threads:
        return _threadsHtml(embed.url);
    }
  }

  // A site's own player page (LinkedIn, Vimeo, Dailymotion, TikTok) in a
  // frame filling the card. Ready once the frame has loaded.
  static String _frameHtml(String src, {String background = '#000'}) =>
      '''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>html,body{margin:0;padding:0;height:100%;background:$background;overflow:hidden}iframe{position:absolute;top:0;left:0;width:100%;height:100%;border:0}</style>
</head><body>
<iframe src="${_attr(src)}" allow="autoplay; fullscreen; picture-in-picture; encrypted-media" allowfullscreen
  onload="try{PlotPost.postMessage('ready');}catch(e){}"></iframe>
</body></html>''';

  // Threads' own embed of the post (like Instagram's).
  static String _threadsHtml(String url) =>
      '''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>html,body{margin:0;padding:0;background:#fff}.text-post-media{margin:0 auto!important}</style>
</head><body>
<blockquote class="text-post-media" data-text-post-permalink="${_attr(url)}" data-text-post-version="0"><a href="${_attr(url)}"></a></blockquote>
<script>
function send(m){try{PlotPost.postMessage(m);}catch(e){}}
function report(){send('height:'+Math.ceil(document.body.scrollHeight));}
if(window.ResizeObserver){new ResizeObserver(report).observe(document.body);}
var tries=0,timer=setInterval(function(){
  tries++;report();
  if(document.querySelector('iframe')){send('ready');}
  if(tries>60)clearInterval(timer);
},250);
</script>
<script async src="https://www.threads.net/embed.js"></script>
</body></html>''';

  // X's own embed of the post (its video plays inside, started by a tap).
  static String _xHtml(String url, int width) =>
      '''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>html,body{margin:0;padding:0;background:#fff}.twitter-tweet{margin:0 auto!important}</style>
</head><body>
<blockquote class="twitter-tweet" data-conversation="none" data-dnt="true" data-media-max-width="$width"><a href="${_attr(url)}"></a></blockquote>
<script>
function send(m){try{PlotPost.postMessage(m);}catch(e){}}
function report(){send('height:'+Math.ceil(document.body.scrollHeight));}
if(window.ResizeObserver){new ResizeObserver(report).observe(document.body);}
window.twttr=(function(d,s,id){var js,fjs=d.getElementsByTagName(s)[0],t=window.twttr||{};
  if(d.getElementById(id))return t;js=d.createElement(s);js.id=id;js.async=true;
  js.src="https://platform.twitter.com/widgets.js";fjs.parentNode.insertBefore(js,fjs);
  t._e=[];t.ready=function(f){t._e.push(f);};return t;}(document,"script","twitter-wjs"));
twttr.ready(function(t){
  t.events.bind('rendered',function(e){
    if(e.target&&e.target.tagName==='IFRAME'){send('ready');report();}
    else{send('error:x');}
  });
});
var tries=0,timer=setInterval(function(){tries++;report();if(tries>60)clearInterval(timer);},250);
</script>
</body></html>''';

  // YouTube's IFrame player, silent, inline. It starts only when the app
  // says (the player is on screen) and never loops on its own.
  static String _youtubeHtml(String id) =>
      '''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;padding:0;height:100%;background:#000;overflow:hidden}#player{position:absolute;top:0;left:0;width:100%;height:100%}</style>
</head><body><div id="player"></div>
<script>
var player=null,ready=false,wantPlay=false;
function send(m){try{PlotPost.postMessage(m);}catch(e){}}
function onYouTubeIframeAPIReady(){
  player=new YT.Player('player',{width:'100%',height:'100%',videoId:'$id',
    playerVars:{playsinline:1,mute:1,rel:0,controls:1,origin:'$plotPostPlayerOrigin',widget_referrer:'$plotPostPlayerOrigin'},
    events:{
      onReady:function(){ready=true;player.mute();send('ready');if(wantPlay)player.playVideo();},
      onError:function(e){send('error:'+e.data);}
    }});
}
function plotpostPlay(){wantPlay=true;if(ready)player.playVideo();}
function plotpostPause(){wantPlay=false;if(ready)player.pauseVideo();}
</script>
<script src="https://www.youtube.com/iframe_api"></script>
</body></html>''';

  // Facebook's official video frame (works for videos and reels).
  String _facebookFrameUrl(int width) {
    final height = (_isTall ? width * 16 / 9 : width * 9 / 16).round();
    return Uri.https('www.facebook.com', '/plugins/video.php', {
      'href': _embedUrl,
      'show_text': 'false',
      'width': '$width',
      'height': '$height',
    }).toString();
  }

  // Instagram's own embed page of the post. It can't be started by the app.
  String get _instagramEmbedUrl => '${widget.embed.url}embed/';

  // Run on Instagram's embed page: finds the post's photo or video (the
  // widest, biggest picture on the page), shifts the page up so it sits at
  // the top, and reports its height, so the card shows only the media and
  // Instagram's header (profile line) and footer (likes, comments, "View
  // more on Instagram") are cut off.
  static const String _instagramCropJs = r'''
(function(){
  if(window.__plotpostCrop)return;window.__plotpostCrop=1;
  function send(m){try{PlotPost.postMessage(m);}catch(e){}}
  var st=document.createElement('style');
  st.textContent='html,body{overflow:hidden!important;margin:0!important;background:#fff!important}';
  document.documentElement.appendChild(st);
  var offset=0,last=-1,ready=false;
  function media(){
    var best=null,area=0,w=window.innerWidth;
    document.querySelectorAll('video,img').forEach(function(el){
      var r=el.getBoundingClientRect(),a=r.width*r.height;
      if(r.width>=w*0.6&&a>area){area=a;best=el;}
    });
    return best;
  }
  function fit(){
    var el=media();if(!el)return;
    var r=el.getBoundingClientRect();
    if(r.height<50)return;
    var top=Math.round(r.top+offset);
    if(top!==offset){offset=top;document.body.style.transform='translateY('+(-top)+'px)';}
    var h=Math.floor(r.height);
    if(h!==last){last=h;send('height:'+h);}
    if(!ready){ready=true;send('ready');}
  }
  if(window.ResizeObserver){new ResizeObserver(fit).observe(document.body);}
  var tries=0,timer=setInterval(function(){tries++;fit();if(tries>80)clearInterval(timer);},250);
  fit();
})();
''';

  @override
  void dispose() {
    _readyTimer?.cancel();
    _feed.removeListener(_sync);
    _feed.forget(this);
    _tickerMode?.removeListener(_onScreenShownChanged);
    super.dispose();
  }

  // ----------------------------------------------------------- the widget

  /// How tall the player is before the site reports its own height.
  double _startHeight(double width) {
    final embed = widget.embed;
    switch (embed.kind) {
      case EmbedKind.youtube:
        return width * (embed.isTall ? 5 / 4 : 9 / 16);
      case EmbedKind.facebook:
        return _isTall ? width * 1.6 : width * 9 / 16;
      case EmbedKind.instagram:
        // Just the photo or video; its real height is reported once loaded.
        return width * (embed.isTall ? 1.25 : 1.0);
      case EmbedKind.x:
        return width * 9 / 16 + 220;
      case EmbedKind.linkedin:
        // The post's header and text above its video or picture.
        return width * 9 / 16 + 260;
      case EmbedKind.vimeo:
      case EmbedKind.dailymotion:
        return width * 9 / 16;
      case EmbedKind.tiktok:
        // A tall video, kept shorter than the screen.
        return width * 1.6;
      case EmbedKind.threads:
        return width + 160;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final start = _startHeight(width);
        // YouTube keeps its shape; Facebook and Instagram grow to fit
        // their post (within limits, so one post can't fill the feed).
        final height = _fixedHeight
            ? start
            : (_contentHeight ?? start).clamp(200.0, width * 2.2);
        final controller = _controller;
        return VisibilityDetector(
          key: _detectorKey,
          onVisibilityChanged: _onVisibilityChanged,
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Underneath: the cover, until the player is ready.
                if (!_ready || controller == null) _cover(),
                if (controller != null && !_failed)
                  Opacity(
                    opacity: _ready ? 1 : 0,
                    child: WebViewWidget(controller: controller),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _cover() {
    final cover = widget.cover;
    final site = widget.embed.siteName;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_failed)
          const ColoredBox(color: Colors.black)
        else if (cover != null && cover.isNotEmpty)
          PropertyImage(
            path: cover,
            fit: BoxFit.cover,
            cacheWidth: 1080,
            errorBuilder: (_, _, _) => widget.fallback,
          )
        else
          widget.fallback,
        if (!_failed) Container(color: Colors.black.withValues(alpha: 0.25)),
        Center(
          child: _failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_off_outlined,
                      color: Colors.white70,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "This video can't play here",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: widget.onOpenOriginal,
                      icon: const Icon(Icons.north_east_rounded, size: 18),
                      label: Text('View on $site'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                  ],
                )
              : Semantics(
                  label: '$site video. It loads when you stop on it.',
                  child: _playing
                      ? const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                        ),
                ),
        ),
        Positioned(
          left: 12,
          bottom: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              site,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
