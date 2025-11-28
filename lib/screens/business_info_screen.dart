import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../helpers/database_helper.dart';

class BusinessInfoScreen extends StatefulWidget {
  final String currentUserRole; // 'admin' o 'user'
  final String currentUserName; // nombre de usuario actual, ej: 'admin', 'pepe'

  const BusinessInfoScreen({
    super.key,
    required this.currentUserRole,
    required this.currentUserName,
  });

  @override
  State<BusinessInfoScreen> createState() => _BusinessInfoScreenState();
}

class _BusinessInfoScreenState extends State<BusinessInfoScreen> {
  final dbHelper = DatabaseHelper.instance;
  final picker = ImagePicker();

  final TextEditingController nameController = TextEditingController();
  final TextEditingController addressController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController bankController = TextEditingController();
  final TextEditingController trialDaysController = TextEditingController();

  String? logoPath;
  String? qrPath;
  bool isLoading = true;

  // Solo el usuario "admin" original puede editar el trialDays
  bool get isAdmin => widget.currentUserRole == 'admin' && widget.currentUserName == 'admin';

  @override
  void initState() {
    super.initState();
    _loadBusinessInfo();
  }

  Future<void> _loadBusinessInfo() async {
    final info = await dbHelper.getBusinessInfo();
    if (info != null) {
      nameController.text = info['name'] ?? '';
      addressController.text = info['address'] ?? '';
      phoneController.text = info['phone'] ?? '';
      emailController.text = info['email'] ?? '';
      bankController.text = info['bankAccount'] ?? '';
      logoPath = info['logoPath'];
      qrPath = info['qrCodePath'];
      trialDaysController.text = (info['trial_days'] ?? '').toString();
    }
    setState(() => isLoading = false);
  }

  Future<void> _pickImage(bool isLogo) async {
    if (!isAdmin) return;

    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (picked != null) {
      final file = File(picked.path);
      if (isLogo) {
        await dbHelper.updateLogoPath(file.path);
        logoPath = file.path;
      } else {
        await dbHelper.updateQrPath(file.path);
        qrPath = file.path;
      }
      setState(() {});
    }
  }

  Future<void> _saveBusinessInfo() async {


    await dbHelper.insertOrUpdateBusinessInfo(
      name: nameController.text,
      address: addressController.text,
      phone: phoneController.text,
      email: emailController.text,
      bankAccount: bankController.text,
      logoPath: logoPath,
      qrCodePath: qrPath,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Información guardada correctamente'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Información del negocio'),
        backgroundColor: Colors.blueAccent,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle('Datos Generales'),
            const SizedBox(height: 10),
            _buildTextField('Nombre del negocio', nameController),
            _buildTextField('Dirección', addressController),
            _buildTextField('Teléfono', phoneController),
            _buildTextField('Correo electrónico', emailController),
            _buildTextField('Cuenta bancaria', bankController),

            // Solo el admin original ve el trialDays


            const SizedBox(height: 20),
            _buildSectionTitle('Logo del negocio'),
            const SizedBox(height: 8),
            _buildImageSelector(isLogo: true, path: logoPath),

            const SizedBox(height: 20),
            _buildSectionTitle('Código QR'),
            const SizedBox(height: 8),
            _buildImageSelector(isLogo: false, path: qrPath),

            const SizedBox(height: 30),
            Center(
              child: ElevatedButton.icon(
                onPressed: _saveBusinessInfo,
                icon: const Icon(Icons.save),
                label: const Text('Guardar cambios'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 30,
                    vertical: 14,
                  ),
                  textStyle: const TextStyle(fontSize: 16),
                ),
              ),
            ),



          ],
        ),
      ),
    );
  }

  // =====================================================
  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.blueAccent,
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: controller,
        enabled: isAdmin,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          filled: !isAdmin,
          fillColor: isAdmin ? null : Colors.grey.shade100,
        ),
      ),
    );
  }

  Widget _buildImageSelector({required bool isLogo, String? path}) {
    return GestureDetector(
      onTap: () {
        if (isAdmin) {
          _pickImage(isLogo);
        } else if (path != null) {
          _showFullImage(path);
        }
      },
      child: Container(
        height: 150,
        width: double.infinity,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade400),
          borderRadius: BorderRadius.circular(12),
          color: Colors.grey.shade100,
        ),
        child: path != null
            ? ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            File(path),
            fit: BoxFit.cover,
          ),
        )
            : Center(
          child: Icon(
            isLogo ? Icons.add_photo_alternate : Icons.qr_code_2,
            size: 60,
            color: Colors.grey.shade500,
          ),
        ),
      ),
    );
  }

  void _showFullImage(String imagePath) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 5.0,
              child: Image.file(File(imagePath)),
            ),
          ),
        ),
      ),
    );
  }
}
