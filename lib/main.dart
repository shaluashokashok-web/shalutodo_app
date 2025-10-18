import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart'; // ✅ NEW IMPORT

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

  if (await Permission.notification.isDenied) {
    await Permission.notification.request();
  }

  final plugin = FlutterLocalNotificationsPlugin();

  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidSettings);

  await plugin.initialize(initSettings,
    onDidReceiveNotificationResponse: (response) {
      print('🔔 Notification tapped!');
    },
  );

  const androidChannel = AndroidNotificationChannel(
    'todo_channel_id',
    'Todo Notifications',
    description: 'Channel for Todo reminder alerts',
    importance: Importance.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('my_sound'),
  );

  await plugin
      .resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(androidChannel);

  runApp(const MyApp());
}

class Todo {
  String title;
  DateTime? dueDate;
  bool isDone;

  Todo({required this.title, this.dueDate, this.isDone = false});

  Map<String, dynamic> toJson() => {
    'title': title,
    'dueDate': dueDate?.toIso8601String(),
    'isDone': isDone,
  };

  factory Todo.fromJson(Map<String, dynamic> json) => Todo(
    title: json['title'],
    dueDate:
    json['dueDate'] != null ? DateTime.parse(json['dueDate']) : null,
    isDone: json['isDone'],
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    const darkBlue = Color(0xFF0D47A1);

    return MaterialApp(
      title: 'Shalu Todo 📜',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: darkBlue,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.light(
          primary: darkBlue,
          secondary: Colors.blue.shade100,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: darkBlue,
          foregroundColor: Colors.white,
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: darkBlue,
          foregroundColor: Colors.white,
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: MaterialStateProperty.all(darkBlue),
        ),
      ),
      home: const TodoApp(),
    );
  }
}

class TodoApp extends StatefulWidget {
  const TodoApp({super.key});
  @override
  State<TodoApp> createState() => _TodoAppState();
}

class _TodoAppState extends State<TodoApp> {
  final List<Todo> _todos = [];
  final TextEditingController _controller = TextEditingController();
  DateTime? _selectedDate;
  int? _editIndex;

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
  FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    _loadTodos();
    _logDeviceInfo(); // ✅ NEW CALL
  }

  // ✅ NEW METHOD
  Future<void> _logDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    final androidInfo = await deviceInfo.androidInfo;

    print('📱 Manufacturer: ${androidInfo.manufacturer}');
    print('📱 Model: ${androidInfo.model}');
    print('📱 Android Version: ${androidInfo.version.release}');
    print('📱 SDK: ${androidInfo.version.sdkInt}');
    print('📱 Is Physical Device: ${androidInfo.isPhysicalDevice}');

    if (!androidInfo.isPhysicalDevice) {
      print('⚠️ Running on Emulator');
    } else {
      print('✅ Running on Physical Device');
    }
  }

  Future<void> _saveTodos() async {
    final prefs = await SharedPreferences.getInstance();
    final data = _todos.map((todo) => jsonEncode(todo.toJson())).toList();
    await prefs.setStringList('todos', data);
  }

  Future<void> _loadTodos() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getStringList('todos');
    if (data != null) {
      setState(() {
        _todos.clear();
        _todos.addAll(data.map((item) => Todo.fromJson(jsonDecode(item))));
      });
    }
  }

  void _showNotification(String title, DateTime dateTime) async {
    print('🔔 Scheduling notification for: $title at $dateTime');

    final androidDetails = AndroidNotificationDetails(
      'todo_channel_id',
      'Todo Notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('my_sound'),
    );

    final notificationDetails = NotificationDetails(android: androidDetails);

    await _notificationsPlugin.zonedSchedule(
      title.hashCode,
      'Reminder ⏰',
      title,
      tz.TZDateTime.from(dateTime, tz.local),
      notificationDetails,
      androidAllowWhileIdle: true,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: null,
    );
  }

  void _addOrEditTask() {
    String text = _controller.text.trim();
    if (text.isEmpty) return;

    Todo newTodo = Todo(title: text, dueDate: _selectedDate);

    setState(() {
      if (_editIndex != null) {
        newTodo.isDone = _todos[_editIndex!].isDone;
        _todos[_editIndex!] = newTodo;
        _editIndex = null;
      } else {
        _todos.add(newTodo);

        if (_selectedDate != null && _selectedDate!.isAfter(DateTime.now())) {
          _showNotification(text, _selectedDate!);
        }
      }
    });

    _controller.clear();
    _selectedDate = null;
    Navigator.pop(context);
    _saveTodos();
  }

  void _openBottomSheet({Todo? todo, int? index}) {
    if (todo != null && index != null) {
      _controller.text = todo.title;
      _selectedDate = todo.dueDate;
      _editIndex = index;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding:
        MediaQuery.of(context).viewInsets.add(const EdgeInsets.all(16)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _controller,
              decoration: const InputDecoration(
                labelText: 'Task',
                prefixIcon: Icon(Icons.task),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _selectedDate == null
                        ? '🗓 No date selected'
                        : '🗓 ' +
                        DateFormat.yMMMd().add_jm().format(_selectedDate!),
                    style: const TextStyle(
                        fontWeight: FontWeight.w500, color: Colors.blue),
                  ),
                ),
                IconButton(
                  icon:
                  const Icon(Icons.calendar_today, color: Color(0xFF0D47A1)),
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2100),
                    );
                    if (date != null) {
                      final time = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.now(),
                      );
                      if (time != null) {
                        setState(() {
                          _selectedDate = DateTime(
                            date.year,
                            date.month,
                            date.day,
                            time.hour,
                            time.minute,
                          );
                        });
                      }
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: Icon(_editIndex != null ? Icons.edit : Icons.add),
              label: Text(_editIndex != null ? 'Update Task' : 'Add Task'),
              onPressed: _addOrEditTask,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alarmTasks =
    _todos.where((t) => t.dueDate != null && !t.isDone).toList();
    final activeTasks =
    _todos.where((t) => !t.isDone && t.dueDate == null).toList();
    final completedTasks = _todos.where((t) => t.isDone).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shalu Todo 📜'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openBottomSheet(),
        child: const Icon(Icons.add),
      ),
      body: _todos.isEmpty
          ? const Center(
        child: Text(
          'No tasks yet. Add some!',
          style: TextStyle(fontSize: 18, color: Colors.black54),
        ),
      )
          : Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: ListView(
          children: [
            if (alarmTasks.isNotEmpty) _sectionTitle('⏰ Alarm Tasks'),
            ...alarmTasks.map((todo) => _buildTodoCard(todo)),
            if (activeTasks.isNotEmpty) _sectionTitle('🔥 Active Tasks'),
            ...activeTasks.map((todo) => _buildTodoCard(todo)),
            if (completedTasks.isNotEmpty)
              _sectionTitle('✅ Completed Tasks'),
            ...completedTasks.map((todo) => _buildTodoCard(todo)),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Color(0xFF0D47A1),
        ),
      ),
    );
  }

  Widget _buildTodoCard(Todo todo) {
    int index = _todos.indexOf(todo);
    final isCompleted = todo.isDone;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: isCompleted ? Colors.blue.shade50 : Colors.white,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: Checkbox(
          value: todo.isDone,
          onChanged: (val) {
            setState(() {
              todo.isDone = val!;
            });
            _saveTodos();
          },
        ),
        title: Text(
          todo.title,
          style: TextStyle(
            decoration: isCompleted
                ? TextDecoration.lineThrough
                : TextDecoration.none,
            color: isCompleted ? Colors.grey : Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: todo.dueDate != null
            ? Text(
          DateFormat.yMMMd().add_jm().format(todo.dueDate!),
          style: const TextStyle(color: Colors.black54),
        )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit, color: Colors.indigo),
              onPressed: () => _openBottomSheet(todo: todo, index: index),
            ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () {
                setState(() {
                  _todos.removeAt(index);
                });
                _saveTodos();
              },
            ),
          ],
        ),
      ),
    );
  }
}
