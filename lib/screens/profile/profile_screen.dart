import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../services/database_service.dart';
import '../../services/auth_service.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = Provider.of<DatabaseService>(context);
    final auth = Provider.of<AuthService>(context, listen: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text("I ka Profil"),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            label: const Text(
              "K'a bɔ",
              style: TextStyle(color: Colors.redAccent),
            ),
            onPressed: () async => await auth.signOut(), // [cite: 36]
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: db.getUserData(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text("Profile data not found."));
          }

          var data = snapshot.data!.data() as Map<String, dynamic>;

          // Format the account creation date [cite: 36]
          String joinedDate = "Unknown";
          if (data['createdAt'] != null) {
            DateTime dt = (data['createdAt'] as Timestamp).toDate();
            joinedDate = DateFormat('yyyy-MM-dd HH:mm').format(dt);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              16,
              16,
              16,
              80,
            ), // Padding for docked mic
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 45,
                  backgroundColor: Colors.blue,
                  child: Icon(Icons.person, size: 50, color: Colors.white),
                ),
              ),
              const SizedBox(height: 24),
              _buildProfileItem(
                Icons.badge,
                "I ka ID",
                data['clientId'] ?? 'N/A',
              ),
              const Divider(),
              _buildProfileItem(
                Icons.person_outline,
                "I tɔgɔ",
                data['fullName'] ?? 'N/A',
              ),
              const Divider(),
              _buildProfileItem(Icons.email, "Email", data['email'] ?? 'N/A'),
              const Divider(),
              _buildProfileItem(
                Icons.account_balance,
                "Kɔnti nimɔrɔ",
                data['accountNumber'] ?? 'N/A',
              ),
              const Divider(),
              _buildProfileItem(
                Icons.calendar_today,
                "Kɔnti dilan don",
                joinedDate,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProfileItem(IconData icon, String label, String value) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: Colors.blue),
      ),
      title: Text(
        label,
        style: const TextStyle(fontSize: 12, color: Colors.grey),
      ),
      subtitle: Text(
        value,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Colors.black87,
        ),
      ),
    );
  }
}
