import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:confetti/confetti.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:lottie/lottie.dart';
import 'package:flip_card/flip_card.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

// Instancia global de notificaciones
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();
ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.light);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializar Notificaciones y Timezones
  tz.initializeTimeZones();
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initializationSettings =
      InitializationSettings(android: initializationSettingsAndroid);
  await flutterLocalNotificationsPlugin.initialize(initializationSettings);

  await Hive.initFlutter();
  var box = await Hive.openBox('voleyBox');
  bool isDark = box.get('darkMode', defaultValue: false);
  themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
              primarySwatch: Colors.blue,
              useMaterial3: true,
              brightness: Brightness.light),
          darkTheme: ThemeData(
              brightness: Brightness.dark,
              primarySwatch: Colors.blue,
              useMaterial3: true),
          themeMode: mode,
          home: const TorneoApp(),
        );
      },
    );
  }
}

class TorneoApp extends StatefulWidget {
  const TorneoApp({super.key});
  @override
  State<TorneoApp> createState() => _TorneoAppState();
}

class _TorneoAppState extends State<TorneoApp> {
  final Box box = Hive.box('voleyBox');
  final CarouselSliderController _carouselController =
      CarouselSliderController();
  final List<String> clubes = [
    "Club Águilas",
    "Club Titanes",
    "Club Rayos",
    "Club Halcones"
  ];
  late ConfettiController _confettiController;
  Timer? _timerRecarga;
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _confettiController =
        ConfettiController(duration: const Duration(seconds: 5));
    if (box.get('lista1') == null) {
      box.put('lista1', List<int>.generate(24, (i) => i));
      box.put('obtenidos', <int>[]);
      box.put('intentosDisponibles', 2);
      box.put('proximaRecarga',
          DateTime.now().add(const Duration(minutes: 2)).toIso8601String());
      box.put('codigoPremio', '');
    }
    _verificarYRecargarLanzamientos();
    _timerRecarga = Timer.periodic(
        const Duration(minutes: 1),
        // _timerRecarga = Timer.periodic(const Duration(minutes: 10),
        (timer) => _verificarYRecargarLanzamientos());

    // SOLICITAR PERMISO (Para Android 13+)
    flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  // --- FUNCIÓN PARA PROGRAMAR NOTIFICACIÓN ---
  Future<void> _programarAvisoLanzamientos() async {
    await flutterLocalNotificationsPlugin.zonedSchedule(
      0,
      '¡Lanzamientos Disponibles! 🏐',
      'Ya podés conseguir 3 nuevos jugadores para tu álbum.',
      tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1)),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'voley_channel',
          'Canal Voley',
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  void _verificarYRecargarLanzamientos() {
    String? fechaStr = box.get('proximaRecarga');
    if (fechaStr != null) {
      DateTime proxima = DateTime.parse(fechaStr);
      if (DateTime.now().isAfter(proxima)) {
        setState(() {
          box.put('intentosDisponibles', 2);
          box.put('proximaRecarga',
              DateTime.now().add(const Duration(minutes: 2)).toIso8601String());
        });
      }
    }
  }

// MODIFI CANT HORAS leon fre: L136, L93, noL460, L97
  void sortearJugadores() {
    _verificarYRecargarLanzamientos();
    int intentos = box.get('intentosDisponibles', defaultValue: 0);
    List<int> obtenidos =
        List<int>.from(box.get('obtenidos', defaultValue: []));
    if (obtenidos.length == 24) {
      _mostrarDialogoAlbumCompleto();
      return;
    }
    if (intentos <= 0) {
      _mostrarMensajeEspera();
      return;
    }

    List<int> lista1 = List<int>.from(box.get('lista1'));
    List<int> disponibles = lista1
        .where((id) => obtenidos.where((o) => o ~/ 6 == id ~/ 6).length < 6)
        .toList();
    if (disponibles.isEmpty) {
      _mostrarDialogoAlbumCompleto();
      return;
    }

    disponibles.shuffle();
    List<int> seleccionados = disponibles.take(3).toList();
    lista1.removeWhere((id) => seleccionados.contains(id));
    obtenidos.addAll(seleccionados);

    int nuevosIntentos = intentos - 1;
    box.put('lista1', lista1);
    box.put('obtenidos', obtenidos.toSet().toList());
    box.put('intentosDisponibles', nuevosIntentos);

    // Si se quedó sin intentos, programamos la notificación para mañana
    if (nuevosIntentos == 0) {
      _programarAvisoLanzamientos();
    }

    setState(() {});
    _mostrarAnimacionPremio(seleccionados);
    if (obtenidos.length == 24) _mostrarDialogoAlbumCompleto();
  }

  // ... (Resto de funciones: _mostrarMensajeEspera, _mostrarAnimacionPremio, _buildBody, etc.) ...
  // El código UI (Scaffold, AppBar, CarouselSlider, FlipCard) se mantiene igual al anterior.

  @override
  void dispose() {
    _confettiController.dispose();
    _timerRecarga?.cancel();
    super.dispose();
  }

  // --- MÉTODOS DE UI SIMPLIFICADOS PARA EL EJEMPLO (MANTENER LOS ANTERIORES) ---
  @override
  Widget build(BuildContext context) {
    List<int> obtenidos =
        List<int>.from(box.get('obtenidos', defaultValue: []));
    int intentos = box.get('intentosDisponibles', defaultValue: 0);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Voley App",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.blue,
        bottom: _currentTab == 0
            ? PreferredSize(
                preferredSize: const Size.fromHeight(60),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10)),
                      child: DropdownButton<int>(
                        hint: const Text("Buscar Club...",
                            style: TextStyle(color: Colors.white)),
                        isExpanded: true,
                        iconEnabledColor: Colors.white,
                        onChanged: (val) =>
                            _carouselController.animateToPage(val!),
                        items: List.generate(
                            4,
                            (i) => DropdownMenuItem(
                                value: i,
                                child: Row(
                                  children: [
                                    Image.asset("assets/jugadores/logo_$i.png",
                                        width: 30),
                                    const SizedBox(width: 10),
                                    Text(clubes[i]),
                                  ],
                                ))),
                      ),
                    ),
                  ),
                ),
              )
            : null,
      ),
      body: _buildBody(obtenidos),
      floatingActionButton: FloatingActionButton(
        onPressed: sortearJugadores,
        shape: const CircleBorder(),
        backgroundColor: Colors.blue,
        child: Stack(alignment: Alignment.center, children: [
          const Icon(Icons.add, color: Colors.white, size: 30),
          Transform.translate(
              offset: const Offset(15, -15),
              child: CircleAvatar(
                  radius: 15,
                  backgroundColor: Colors.red,
                  child: Text("$intentos",
                      style: const TextStyle(
                          fontSize: 15,
                          color: Colors.white,
                          fontWeight: FontWeight.bold)))),
        ]),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        color: Colors.blue,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          IconButton(
              icon: Icon(Icons.home,
                  color: _currentTab == 0 ? Colors.amber : Colors.white),
              onPressed: () => setState(() => _currentTab = 0)),
          IconButton(
              icon: Icon(Icons.calendar_month,
                  color: _currentTab == 1 ? Colors.amber : Colors.white),
              onPressed: () => setState(() => _currentTab = 1)),
          const SizedBox(width: 40),
          IconButton(
              icon: Icon(Icons.person,
                  color: _currentTab == 2 ? Colors.amber : Colors.white),
              onPressed: () => setState(() => _currentTab = 2)),
          IconButton(
              icon: const Icon(Icons.settings, color: Colors.white),
              onPressed: () {}),
        ]),
      ),
    );
  }

  Widget _buildBody(List<int> obtenidos) {
    if (_currentTab == 1) return _buildFixture();
    if (_currentTab == 2) return _buildPerfil(obtenidos);

    return CarouselSlider.builder(
      carouselController: _carouselController,
      itemCount: 4,
      options: CarouselOptions(
          height: 520, enlargeCenterPage: true, enableInfiniteScroll: false),
      itemBuilder: (context, clubIndex, _) {
        int inicio = clubIndex * 6;
        int cant =
            obtenidos.where((id) => id >= inicio && id < inicio + 6).length;
        return FlipCard(
          direction: FlipDirection.HORIZONTAL,
          front: _buildCardFrente(clubIndex, cant),
          back: _buildCardAtras(clubIndex, inicio, obtenidos),
        );
      },
    );
  }

  Widget _buildCardFrente(int clubIndex, int cant) {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text("Toca para abrir",
              style: TextStyle(color: Colors.grey, fontSize: 10)),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.all(30.0),
                  child: Image.asset("assets/jugadores/logo_$clubIndex.png",
                      fit: BoxFit.contain))),
          Text(clubes[clubIndex],
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 10),
              child: LinearProgressIndicator(value: cant / 6, minHeight: 10)),
          Text("$cant / 6 Jugadores",
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildCardAtras(int clubIndex, int inicio, List<int> obtenidos) {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Image.asset("assets/jugadores/logo_$clubIndex.png", width: 30),
              const SizedBox(width: 10),
              Text(clubes[clubIndex],
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
            ]),
          ),
          const Divider(),
          Expanded(
              child: GridView.builder(
            padding: const EdgeInsets.all(15),
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 0.7,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10),
            itemCount: 6,
            itemBuilder: (context, i) {
              int id = inicio + i;
              bool tiene = obtenidos.contains(id);
              return Container(
                decoration: BoxDecoration(
                    color: Colors.grey, borderRadius: BorderRadius.circular(8)),
                child: tiene
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset("assets/jugadores/jugador_$id.png",
                            fit: BoxFit.cover))
                    : const Icon(Icons.lock, color: Colors.white),
              );
            },
          )),
          const Text("Toca para volver",
              style: TextStyle(color: Colors.grey, fontSize: 10)),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildFixture() {
    return InteractiveViewer(
        child: Center(
            child: CachedNetworkImage(
                imageUrl: "https://placeholder.com",
                placeholder: (context, url) =>
                    Lottie.network('https://lottie.host', width: 200),
                errorWidget: (context, url, error) =>
                    const Icon(Icons.error))));
  }

  Widget _buildPerfil(List<int> obtenidos) {
    bool isDark = themeNotifier.value == ThemeMode.dark;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CircleAvatar(radius: 50, child: Icon(Icons.person, size: 50)),
        const SizedBox(height: 20),
        SwitchListTile(
            title: const Text("Modo Oscuro"),
            value: isDark,
            onChanged: (v) {
              themeNotifier.value = v ? ThemeMode.dark : ThemeMode.light;
              box.put('darkMode', v);
              setState(() {});
            }),
        const Divider(indent: 40, endIndent: 40),
        Text("Total: ${obtenidos.length} / 24"),
        const SizedBox(height: 20),

        // --- BOTÓN DE PRUEBA DE NOTIFICACIÓN ---
        ElevatedButton.icon(
          onPressed: () {
            flutterLocalNotificationsPlugin.show(
              99,
              'Prueba de Conexión',
              'Si ves esto, las notificaciones funcionan.',
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  'voley_channel',
                  'Canal Voley',
                  importance: Importance.max,
                  priority: Priority.high,
                ),
              ),
            );
          },
          icon: const Icon(Icons.notifications_active),
          label: const Text("PROBAR NOTIFICACIÓN AHORA"),
        ),
        // ---------------------------------------

        const SizedBox(height: 10),
        if (obtenidos.length == 24)
          ElevatedButton(
              onPressed: _mostrarDialogoAlbumCompleto,
              child: const Text("VER PREMIO")),
      ],
    );
  }

  void _mostrarMensajeEspera() {
    DateTime proxima = DateTime.parse(box.get('proximaRecarga'));
    Duration resta = proxima.difference(DateTime.now());
    showDialog(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text("Agotado"),
                content: Text(
                    "Faltan ${resta.inHours}h ${resta.inMinutes.remainder(60)}m"),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text("OK"))
                ]));
  }

  void _mostrarAnimacionPremio(List<int> nuevos) {
    showDialog(
        context: context,
        builder: (context) => AlertDialog(
                backgroundColor: Colors.black87,
                title: const Text("NUEVOS FICHAJES",
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                content: Row(
                    children: nuevos
                        .map((id) => Expanded(
                            child: Padding(
                                padding: const EdgeInsets.all(2.0),
                                child: Image.asset(
                                    "assets/jugadores/jugador_$id.png",
                                    fit: BoxFit.cover))))
                        .toList()),
                actions: [
                  Center(
                      child: ElevatedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text("¡GENIAL!")))
                ]));
  }

  void _mostrarDialogoAlbumCompleto() {
    _confettiController.play();
    if (box.get('codigoPremio') == '')
      box.put('codigoPremio', 'VOL-${math.Random().nextInt(9999)}');
    showDialog(
        context: context,
        builder: (context) => Stack(alignment: Alignment.topCenter, children: [
              AlertDialog(
                  title: const Text("¡COMPLETO!"),
                  content: Text("CÓDIGO: ${box.get('codigoPremio')}")),
              ConfettiWidget(
                  confettiController: _confettiController,
                  blastDirectionality: BlastDirectionality.explosive)
            ]));
  }
}
