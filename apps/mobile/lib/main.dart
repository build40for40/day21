import 'package:flutter/material.dart';

import 'api.dart';
import 'config.dart';

void main() {
  runApp(Day21App(api: Api(base: apiBase)));
}

class Day21App extends StatelessWidget {
  const Day21App({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Day21',
      debugShowCheckedModeBanner: false,
      home: GreetingScreen(api: api),
    );
  }
}

class GreetingScreen extends StatefulWidget {
  const GreetingScreen({super.key, required this.api});

  final Api api;

  @override
  State<GreetingScreen> createState() => _GreetingScreenState();
}

class _GreetingScreenState extends State<GreetingScreen> {
  late Future<String> _greeting;

  @override
  void initState() {
    super.initState();
    _greeting = widget.api.greeting();
  }

  void _retry() {
    setState(() {
      _greeting = widget.api.greeting();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: FutureBuilder(future: _greeting, builder: _show),
          ),
        ),
      ),
    );
  }

  Widget _show(BuildContext context, AsyncSnapshot<String> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const CircularProgressIndicator();
    }
    if (snapshot.hasError) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text("Couldn't reach the Worker."),
          const SizedBox(height: 16),
          FilledButton(onPressed: _retry, child: const Text('Try again')),
        ],
      );
    }
    return Text(
      snapshot.requireData,
      style: Theme.of(context).textTheme.headlineMedium,
      textAlign: TextAlign.center,
    );
  }
}
