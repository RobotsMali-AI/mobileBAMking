import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passController = TextEditingController();
  bool _isLoading = false;

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Kɔnti kura")),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: "I tɔgɔ"),
            ),
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: "Email"),
              keyboardType: TextInputType.emailAddress,
            ),
            TextField(
              controller: _passController,
              decoration: const InputDecoration(labelText: "Kɔdi"),
              obscureText: true,
            ),
            const SizedBox(height: 24),
            _isLoading
                ? const CircularProgressIndicator()
                : ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  onPressed: () async {
                    if (_nameController.text.isEmpty) {
                      _showError("I tɔgɔ sɛbɛn!");
                      return;
                    }
                    setState(() => _isLoading = true);
                    final result = await context.read<AuthService>().signUp(
                      _emailController.text.trim(),
                      _passController.text.trim(),
                      _nameController.text.trim(),
                    );

                    if (!context.mounted) return;
                    if (result == null) {
                      Navigator.pop(context);
                    } else {
                      _showError(result);
                    }
                    if (mounted) setState(() => _isLoading = false);
                  },
                  child: const Text("Kɔnti dilan"),
                ),
          ],
        ),
      ),
    );
  }
}
