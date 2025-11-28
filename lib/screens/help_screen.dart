import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';

class HelpScreen extends StatefulWidget {
  @override
  _HelpScreenState createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String version = "Cargando...";

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    setState(() {
      version = info.version;
    });
  }

  // ---- Abrir Email ----
  Future<void> _openEmail() async {
    final Uri emailLaunchUri = Uri(
      scheme: 'mailto',
      path: 'info.salesnt@gmail.com',
      query: 'subject=Soporte%20SalesNT',
    );
    launchUrl(emailLaunchUri);
  }

  // ---- Abrir WhatsApp ----
  Future<void> _openWhatsApp() async {
    final String phone = "+5352449259";
    final Uri whatsappUri =
    Uri.parse("https://wa.me/$phone?text=Hola,%20necesito%20soporte%20sobre%20SalesNT");
    launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
  }

  // ---- Compartir App / Contacto ----
  void _shareInfo() {
    Share.share(
      "Soporte SalesNT\nEmail: info.salesnt@gmail.com\nWhatsApp: +53 52449259",
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Información'),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [

                  // LOGO
                  SizedBox(
                    height: 120,
                    child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'SalesNT',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    'Versión: $version',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey[700],
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Divider(height: 30),

                  const Text(
                    'Desarrollado por:',
                    style: TextStyle(fontSize: 16),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Remisel Naranjo Diéguez',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 20),

                  // Email
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.email_outlined),
                      SizedBox(width: 8),
                      Text('ayuda_salesnt@hotmail.com', style: TextStyle(fontSize: 16)),
                    ],
                  ),

                  const SizedBox(height: 10),

                  // WhatsApp
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.phone),
                      SizedBox(width: 8),
                      Text('+53 52449259', style: TextStyle(fontSize: 16)),
                    ],
                  ),

                  const SizedBox(height: 30),

                  // ----- BOTONES -----
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ElevatedButton.icon(
                        icon: const Icon(Icons.email),
                        label: const Text("Email"),
                        onPressed: _openEmail,
                      ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.message),
                        label: const Text("WhatsApp"),
                        onPressed: _openWhatsApp,
                      ),
                    ],
                  ),

                  const SizedBox(height: 15),

                  OutlinedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text("Compartir"),
                    onPressed: _shareInfo,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
