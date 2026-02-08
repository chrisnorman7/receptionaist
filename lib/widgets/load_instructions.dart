import 'package:backstreets_widgets/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_audio_games/flutter_audio_games.dart';
import 'package:receptionaist/gen/assets.gen.dart';
import 'package:receptionaist/widgets/main_screen.dart';

/// Load the name of the model to use.
class LoadInstructions extends StatefulWidget {
  /// Create an instance.
  const LoadInstructions({super.key});

  /// Create state for this widget.
  @override
  LoadInstructionsState createState() => LoadInstructionsState();
}

/// State for [LoadInstructions].
class LoadInstructionsState extends State<LoadInstructions> {
  /// The name of the model.
  String? _modelName;

  /// The instructions for the model.
  String? _instructions;

  /// Initialise state.
  @override
  void initState() {
    super.initState();
    _loadInstructions();
  }

  /// Build a widget.
  @override
  Widget build(final BuildContext context) {
    final modelName = _modelName;
    final instructions = _instructions;
    if (modelName == null || instructions == null) {
      return const LoadingScreen();
    }
    return ProtectSounds(
      sounds: [Assets.loading.asSound(destroy: true)],
      child: MainScreen(modelName: modelName, modelInstructions: instructions),
    );
  }

  /// Load the model name.
  Future<void> _loadInstructions() async {
    final bundle = DefaultAssetBundle.of(context);
    final modelNameString = await bundle.loadString(Assets.model);
    final instructionsString = await bundle.loadString(Assets.instructions);
    if (mounted) {
      setState(() {
        _modelName = modelNameString.trim();
        _instructions = instructionsString;
      });
    }
  }
}
