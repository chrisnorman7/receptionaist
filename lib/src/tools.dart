import 'package:ollama_dart/ollama_dart.dart';

/// Empty arguments.
const emptyArguments = {
  'type': 'object',
  'properties': <String, Map<String, dynamic>>{},
};

/// A tool for getting the current date.
const dateTool = Tool(
  function: ToolFunction(
    name: 'date',
    description: 'Get the current date in a human-readable format.',
    parameters: emptyArguments,
  ),
);

/// The time tool.
const timeTool = Tool(
  function: ToolFunction(
    name: 'time',
    description: 'Get the current time in a human-readable format.',
    parameters: emptyArguments,
  ),
);
