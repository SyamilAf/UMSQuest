import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';

/// TEMPORARY screen for Stage B only -- exercises every AuthService method
/// with plain text fields and buttons so the service can be verified before
/// Stage C replaces this with the real, polished screens (Login, Student
/// Register, Visitor Register, Forgot Password, etc. -- ported from the
/// website's equivalent pages).
class AuthDebugScreen extends StatefulWidget {
  const AuthDebugScreen({super.key});

  @override
  State<AuthDebugScreen> createState() => _AuthDebugScreenState();
}

class _AuthDebugScreenState extends State<AuthDebugScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController(text: 'Test User');
  final _studentIdController = TextEditingController(text: 'BI00000000');
  final _facultyController = TextEditingController(text: 'Faculty of Computing and Informatics');

  bool _busy = false;

  Future<void> _run(String label, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      _showMessage('$label: success');
    } catch (error) {
      _showMessage('$label failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 5)),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _studentIdController.dispose();
    _facultyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Auth Debug (Stage B)')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Colors.grey.shade100,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Current state', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text('loading: ${auth.loading}'),
                    Text('signed in: ${auth.currentUser != null}'),
                    Text('email: ${auth.currentUser?.email ?? '-'}'),
                    Text('emailVerified: ${auth.currentUser?.emailVerified ?? '-'}'),
                    Text('userType: ${auth.userProfile?.userType.value ?? '-'}'),
                    Text('registrationStatus: ${auth.userProfile?.registrationStatus ?? '-'}'),
                    Text('displayName: ${auth.userProfile?.displayName ?? '-'}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
            ),
            TextField(
              controller: _passwordController,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
            ),
            const SizedBox(height: 12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: () => _run(
                    'registerStudentEmail',
                    () => auth.registerStudentEmail(_emailController.text),
                  ),
                  child: const Text('Register Student (email step)'),
                ),
                ElevatedButton(
                  onPressed: () => _run(
                    'registerExternal',
                    () => auth.registerExternal(ExternalRegisterData(
                      displayName: _nameController.text,
                      email: _emailController.text,
                      password: _passwordController.text,
                    )),
                  ),
                  child: const Text('Register External'),
                ),
                ElevatedButton(
                  onPressed: () => _run(
                    'login',
                    () => auth.login(_emailController.text, _passwordController.text),
                  ),
                  child: const Text('Login'),
                ),
                ElevatedButton(
                  onPressed: () => _run('logout', auth.logout),
                  child: const Text('Logout'),
                ),
              ],
            ),

            const Divider(height: 32),
            const Text('Student verification', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: () => _run('resendStudentVerificationEmail', auth.resendStudentVerificationEmail),
                  child: const Text('Resend Student Verification'),
                ),
                ElevatedButton(
                  onPressed: () => _run(
                    'refreshStudentVerificationStatus',
                    () async {
                      final verified = await auth.refreshStudentVerificationStatus();
                      _showMessage('Verified: $verified');
                    },
                  ),
                  child: const Text('Check Student Verification'),
                ),
              ],
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Full name (for completing registration)'),
            ),
            TextField(
              controller: _studentIdController,
              decoration: const InputDecoration(labelText: 'Student ID'),
            ),
            TextField(
              controller: _facultyController,
              decoration: const InputDecoration(labelText: 'Faculty'),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () => _run(
                'completeStudentRegistration',
                () => auth.completeStudentRegistration(StudentDetailsData(
                  displayName: _nameController.text,
                  studentId: _studentIdController.text,
                  faculty: _facultyController.text,
                  password: _passwordController.text,
                )),
              ),
              child: const Text('Complete Student Registration'),
            ),

            const Divider(height: 32),
            const Text('External verification', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: () => _run('resendExternalVerificationEmail', auth.resendExternalVerificationEmail),
                  child: const Text('Resend External Verification'),
                ),
                ElevatedButton(
                  onPressed: () => _run(
                    'refreshExternalVerificationStatus',
                    () async {
                      final verified = await auth.refreshExternalVerificationStatus();
                      _showMessage('Verified: $verified');
                    },
                  ),
                  child: const Text('Check External Verification'),
                ),
              ],
            ),

            const Divider(height: 32),
            ElevatedButton(
              onPressed: () => _run(
                'resetPassword',
                () => auth.resetPassword(_emailController.text),
              ),
              child: const Text('Send Password Reset Email'),
            ),

            if (_busy) const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      ),
    );
  }
}
