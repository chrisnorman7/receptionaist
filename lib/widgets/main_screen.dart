// ignore_for_file: avoid_print

import 'dart:async';

import 'package:backstreets_widgets/screens.dart';
import 'package:backstreets_widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_audio_games/flutter_audio_games.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:intl/intl.dart';
import 'package:ollama_dart/ollama_dart.dart';
import 'package:receptionaist/gen/assets.gen.dart';
import 'package:receptionaist/src/tools.dart';
import 'package:stts/stts.dart';

enum _State { idle, recording, generating }

/// The main screen for the application.
class MainScreen extends StatefulWidget {
  /// Create an instance.
  const MainScreen({
    this.conversationResetTime = const Duration(minutes: 5),
    this.recognitionOptions = const SttRecognitionOptions(
      offline: false,
      contextualStrings: [
        "what's the time",
        "what's the time please",
        'what is the current time',
        "what's the date",
        "what's the date please",
        "what's the current date",
        'what are the opening hours',
        'who are you',
      ],
    ),
    super.key,
  });

  /// How long must elapse between messages before the conversation is reset.
  final Duration conversationResetTime;

  /// The recognition options to use.
  final SttRecognitionOptions recognitionOptions;

  /// Create state for this widget.
  @override
  MainScreenState createState() => MainScreenState();
}

/// State for [MainScreen].
class MainScreenState extends State<MainScreen> {
  /// The loading sounds to use.
  SoundHandle? _loadingSoundHandle;

  /// The state of this widget.
  late _State _state;

  /// The speech to text system.
  late final Stt _stt;

  /// Subscribe to a stream of speech to text results.
  late final StreamSubscription<SttRecognition> _sttSubscription;

  /// The buffer to use for speech to text results.
  late final StringBuffer _speechBuffer;

  /// The text to speech system to use.
  late final Tts _tts;

  /// The Ollama client to use.
  late final OllamaClient _client;

  /// The conversation history.
  late final List<Message> _messages;

  /// The time stamp of the last message.
  late DateTime _lastMessageTime;

  /// Whether we have permission to use speech to text.
  bool? _speechToTextPermission;

  /// Initialise the messages list.
  void _resetConversation() {
    _messages.clear();
  }

  /// Initialise state.
  @override
  void initState() {
    super.initState();
    _state = _State.idle;
    _stt = Stt();
    _speechBuffer = StringBuffer();
    _sttSubscription = _stt.onResultChanged.listen(
      (final e) {
        final text = e.text.trim();
        if (text.isNotEmpty) {
          _speechBuffer
            ..clear()
            ..write('$text ');
        }
        if (e.isFinal) {
          _sendMessage();
        }
      },
      cancelOnError: true,
      onError: (final Object e, final StackTrace s) =>
          print('There was an error in the speech to text system: $e\n$s'),
    );
    _tts = Tts();
    _client = OllamaClient();
    _messages = [];
    _lastMessageTime = DateTime.now();
    _resetConversation();
  }

  /// Dispose of the widget.
  @override
  void dispose() {
    super.dispose();
    _stt
      ..stop()
      ..dispose();
    _sttSubscription.cancel();
    _tts
      ..stop()
      ..dispose();
    _speechBuffer.clear();
    _loadingSoundHandle?.stop();
    _loadingSoundHandle = null;
  }

  /// Build a widget.
  @override
  Widget build(final BuildContext context) {
    final permission = _speechToTextPermission;
    if (permission == null) {
      _getSpeechToTextPermission();
      return const LoadingScreen();
    } else if (!permission) {
      return const SimpleScaffold(
        title: 'Error',
        body: CenterText(
          text: 'You do not have permission to use speech to text.',
          autofocus: true,
        ),
      );
    }
    return SimpleScaffold(
      title: 'Receptionaist',
      body: GameShortcuts(
        shortcuts: [
          GameShortcut(
            title: 'Start or stop recording',
            shortcut: GameShortcutsShortcut.space,
            onStart: (final innerContext) {
              _tts.stop();
              setState(() {
                _state = _State.recording;
              });
              _stt.start(widget.recognitionOptions);
            },
            onStop: (final innerContext) =>
                setState(() => _state = _State.generating),
          ),
          GameShortcut(
            title: 'Speak last message.',
            shortcut: GameShortcutsShortcut.f12,
            onStart: (final innerContext) async {
              await _tts.stop();
              unawaited(_tts.start(_speechBuffer.toString()));
            },
          ),
          GameShortcut(
            title: 'Reset chat',
            shortcut: GameShortcutsShortcut.escape,
            onStart: (final innerContext) => _resetConversation(),
          ),
        ],
        child: Text(_state.name),
      ),
    );
  }

  /// Get permission to use speech to text.
  Future<void> _getSpeechToTextPermission() async {
    final permission = await _stt.hasPermission();
    if (mounted) {
      setState(() {
        _speechToTextPermission = permission;
      });
    }
  }

  /// Send the messages.
  Future<void> _sendMessage() async {
    setState(() {
      _state = _State.generating;
    });
    final now = DateTime.now();
    if (now.difference(_lastMessageTime) > widget.conversationResetTime) {
      _resetConversation();
    }
    final handle = await context.playSound(
      Assets.loading.asSound(destroy: false, looping: true),
    );
    if (mounted) {
      unawaited(_loadingSoundHandle?.stop());
      _loadingSoundHandle = handle;
    } else {
      return;
    }
    try {
      final bundle = DefaultAssetBundle.of(context);
      final modelName = (await bundle.loadString(Assets.model)).trim();
      if (_messages.isEmpty) {
        final instructions = await bundle.loadString(Assets.instructions);
        final company = await bundle.loadString(Assets.company);
        _messages.add(
          Message(
            role: MessageRole.system,
            content: '$instructions\n\n$company',
          ),
        );
      }
      _messages.add(
        Message(role: MessageRole.user, content: _speechBuffer.toString()),
      );
      print('Message: ${_messages.last.content}');
      var response = await _client.generateChatCompletion(
        request: GenerateChatCompletionRequest(
          model: modelName,
          messages: _messages,
          keepAlive: 1,
          tools: [dateTool, timeTool],
        ),
      );
      var calls = 0;
      for (final call in (response.message.toolCalls ?? <ToolCall>[])) {
        final function = call.function;
        if (function == null) {
          continue;
        }
        calls++;
        final String message;
        final name = function.name;
        print('Calling tool $name.');
        if (name == dateTool.function!.name) {
          message = DateFormat('EEEE, dd/MM/yyyy').format(DateTime.now());
        } else if (name == timeTool.function!.name) {
          message = DateFormat('HH:mm').format(DateTime.now());
        } else {
          message = 'Could not find a tool named $name.';
        }
        print(message);
        _messages.add(Message(role: MessageRole.tool, content: message));
      }
      if (calls > 0) {
        response = await _client.generateChatCompletion(
          request: GenerateChatCompletionRequest(
            model: modelName,
            messages: _messages,
          ),
        );
      }
      if (mounted && _state == _State.generating) {
        setState(() {
          _state = _State.idle;
        });
        unawaited(_tts.start(response.message.content));
      }
      // ignore: avoid_catches_without_on_clauses
    } catch (e, s) {
      unawaited(
        _tts.start('There was an error generating the chat completion: $e\n$s'),
      );
    } finally {
      if (mounted && _state == _State.idle) {
        unawaited(_loadingSoundHandle?.stop());
        _loadingSoundHandle = null;
      }
    }
  }
}
