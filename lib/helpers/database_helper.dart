// database_helper.dart
// lib/helpers/database_helper.dart
import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:xml/xml.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  static const String dbName = 'salesnt.db';
  static const int dbVersion = 30; // Agregamos ajustes de inventarios

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB(dbName);
    return _database!;
  }

  get startIsoT00 => null;

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(
      path,
      version: dbVersion,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  // ============================================================
  // CREACIÓN DE TABLAS (nueva instalación)
  // ============================================================
  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        role TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL
      )
    ''');

    // Agregado campo cost (REAL DEFAULT 0.0)
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        barcode TEXT UNIQUE,
        price REAL NOT NULL,
        cost REAL DEFAULT 0.0,
        stock INTEGER NOT NULL,
        categoryId INTEGER,
        unitId INTEGER,
        imagePath TEXT,
        FOREIGN KEY (categoryId) REFERENCES categories (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER,
        total REAL,
        date TEXT,
transfer_name TEXT,
transfer_id TEXT,
customerName TEXT,
transferId TEXT,
phone TEXT,
        FOREIGN KEY (userId) REFERENCES users (id)
      )
    ''');

    await db.execute('''
      ALTER TABLE sales
        ADD COLUMN payment_type TEXT DEFAULT 'cash'
    ''');

    await db.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        saleId INTEGER,
        productId INTEGER,
        quantity INTEGER,
        price REAL,
        FOREIGN KEY (saleId) REFERENCES sales (id),
        FOREIGN KEY (productId) REFERENCES products (id)
      )
    ''');

    // Tabla business_info
    await db.execute('''
      CREATE TABLE business_info (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        address TEXT,
        phone TEXT,
        email TEXT,
        bankAccount TEXT,
        logoPath TEXT,
        qrCodePath TEXT
      )
    ''');

    // Insertar registro por defecto si no hay ninguno
    final existing = await db.query('business_info', limit: 1);
    if (existing.isEmpty) {
      await db.insert('business_info', {
        'name': 'Mi Negocio',
        'address': '',
        'phone': '',
        'email': '',
        'bankAccount': '',
        'logoPath': null,
        'qrCodePath': null

      });
    }

    // Tablas de devoluciones
    await db.execute('''
      CREATE TABLE IF NOT EXISTS returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        saleId INTEGER,
        userId INTEGER,
        date TEXT,
        reason TEXT,
        type TEXT,
        total REAL DEFAULT 0.0,
        FOREIGN KEY (saleId) REFERENCES sales (id),
        FOREIGN KEY (userId) REFERENCES users (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        returnId INTEGER,
        productId INTEGER,
        quantity INTEGER,
        price REAL,
        returnType TEXT,
        restock INTEGER DEFAULT 1,
        FOREIGN KEY (returnId) REFERENCES returns (id),
        FOREIGN KEY (productId) REFERENCES products (id)
      )
    ''');
    // Crear la tabla de ajustes de inventarios

    await db.execute('''
    CREATE TABLE IF NOT EXISTS inventory_adjustments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER,
      product_name TEXT,
      old_stock REAL,
      new_stock REAL,
      reason TEXT,
      date TEXT,
      user_id INTEGER,
      adjustment_type_id INTEGER
    )
  ''');
    // ✅ Agregar tabla de unidades
    await db.execute('''
        CREATE TABLE units (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL
        )
      ''');

    await db.execute('''
      	  CREATE TABLE IF NOT EXISTS adjustment_types (
      	  id INTEGER PRIMARY KEY AUTOINCREMENT,
       	 name TEXT NOT NULL
    	  )
       ''');

    await db.execute('''
    CREATE TABLE IF NOT EXISTS guarantees(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      saleItemId INTEGER,
      productId INTEGER,
      date TEXT,
      warrantyType TEXT,
      customerName TEXT,
      customerPhone TEXT,
customerCI TEXT,
      FOREIGN KEY(saleItemId) REFERENCES sale_items(id),
      FOREIGN KEY(productId) REFERENCES products(id)
    )
  ''');


    // Ficha de costo

    await db.execute('''
    CREATE TABLE product_costs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    productId INTEGER NOT NULL,      -- producto al que pertenece la ficha
    labor_cost REAL DEFAULT 0.0,     -- costo de mano de obra
    other_cost REAL DEFAULT 0.0,     -- otros costos (electricidad, envase, etc.)
    total_cost REAL DEFAULT 0.0,     -- suma de todos los costos,
    FOREIGN KEY(productId) REFERENCES products(id)
     );

  ''');
    await db.execute('''
    CREATE TABLE product_ingredients (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    productCostId INTEGER NOT NULL,  -- relación con la ficha de costo
    ingredientName TEXT NOT NULL,    -- nombre del ingrediente
    quantity REAL NOT NULL,          -- cantidad usada por unidad de producto
    unit TEXT,                       -- unidad (kg, L, pieza, etc.)
    cost REAL NOT NULL,              -- costo del ingrediente usado
    FOREIGN KEY(productCostId) REFERENCES product_costs(id)
      );


  ''');
    await db.execute('''
   CREATE TABLE product_other_costs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    productCostId INTEGER NOT NULL,  -- relación con la ficha de costo
    name TEXT NOT NULL,              -- nombre del costo (Electricidad, Transporte, etc.)
    cost REAL NOT NULL,              -- valor de ese costo
    FOREIGN KEY(productCostId) REFERENCES product_costs(id)
);


  ''');
    await db.execute('''
        CREATE TABLE IF NOT EXISTS  license(
          id INTEGER PRIMARY KEY,
          token TEXT,
          days TEXT,
          startDate TEXT,
          installId TEXT
        )
      ''');



    // --- Usuario por defecto (solo si no existe) ---
    final existingAdmin = await db.query(
      'users',
      where: 'username = ?',
      whereArgs: ['admin'],
      limit: 1,
    );

    if (existingAdmin.isEmpty) {
      await db.insert('users', {
        'username': 'admin',
        'password': 'LasTunas.1000',
        'role': 'admin',
      });
    }

    // Registro vacío inicial del negocio (si no existe)
    final existingBiz = await db.query('business_info', limit: 1);
    if (existingBiz.isEmpty) {
      await db.insert('business_info', {
        'name': 'Mi Negocio',
        'address': '',
        'phone': '',
        'email': '',
        'bankAccount': '',
        'logoPath': null,
        'qrCodePath': null,
      });
    }
  }

  // ============================================================
  // ACTUALIZACIONES DE ESQUEMA (migraciones)
  // ============================================================
  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    // Mantener compatibilidad con versiones anteriores
    if (oldVersion < 4) {
      try {
        await db.execute('ALTER TABLE products ADD COLUMN imagePath TEXT');
      } catch (_) {}
    }

    if (oldVersion < 5) {
      // Crear tabla business_info si no existiera
      await db.execute('''CREATE TABLE IF NOT EXISTS business_info (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT,
          address TEXT,
          phone TEXT,
          email TEXT,
          bankAccount TEXT,
          logoPath TEXT,
          qrCodePath TEXT
        )''');

      // Insertar registro por defecto si no hay ninguno
      final existing = await db.query('business_info', limit: 1);
      if (existing.isEmpty) {
        await db.insert('business_info', {
          'name': 'Mi Negocio',
          'address': '',
          'phone': '',
          'email': '',
          'bankAccount': '',
          'logoPath': null,
          'qrCodePath': null,
        });
      }
    }

    if (oldVersion < 6) {
      // 1) Agregar columna cost a products si no existe
      try {
        final info = await db.rawQuery("PRAGMA table_info(products);");
        final hasCost = info.any((col) => col['name'] == 'cost');
        if (!hasCost) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN cost REAL DEFAULT 0.0;');
        }
      } catch (_) {}

      // 2) Crear tablas de devoluciones si no existen
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS returns (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            saleId INTEGER,
            userId INTEGER,
            date TEXT,
            reason TEXT,
            type TEXT,
            total REAL DEFAULT 0.0,
            FOREIGN KEY (saleId) REFERENCES sales (id),
            FOREIGN KEY (userId) REFERENCES users (id)
          )
        ''');
      } catch (_) {}

      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS return_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            returnId INTEGER,
            productId INTEGER,
            quantity INTEGER,
            price REAL,
            returnType TEXT,
            restock INTEGER DEFAULT 1,
            FOREIGN KEY (returnId) REFERENCES returns (id),
            FOREIGN KEY (productId) REFERENCES products (id)
          )
        ''');
      } catch (_) {}
    }

    if (oldVersion < 7) {
      final info = await db.rawQuery("PRAGMA table_info(sales);");
      final hasPaymentType = info.any((col) => col['name'] == 'payment_type');
      if (!hasPaymentType) {
        await db.execute(
            'ALTER TABLE sales ADD COLUMN payment_type TEXT DEFAULT "cash";');
      }
    }
    if (oldVersion < 8) {
      await db.execute('''
      CREATE TABLE IF NOT EXISTS units (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL
      )
    ''');
      final info = await db.rawQuery("PRAGMA table_info(products);");
      final hasUnit = info.any((col) => col['name'] == 'unitId');
      if (!hasUnit) {
        await db.execute('ALTER TABLE products ADD COLUMN unitId INTEGER;');
      }
    }
    if (oldVersion < 9) {
      await db.execute('''
      CREATE TABLE IF NOT EXISTS inventory_adjustments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        product_name TEXT,
        old_stock REAL,
        new_stock REAL,
        reason TEXT,
        date TEXT
      )
      ''');

    }

    if (oldVersion < 10) {
      await db.execute('''
      ALTER TABLE inventory_adjustments
        ADD COLUMN user_id INTEGER
      ''');


    }



    if (oldVersion < 13) {
      await db.execute('''
         ALTER TABLE sales ADD COLUMN transfer_name TEXT;
      ''');
      await db.execute('''
        ALTER TABLE sales ADD COLUMN transfer_id TEXT;
      ''');
    }
    if (oldVersion < 14) {
      await db.execute('''
      CREATE TABLE IF NOT EXISTS adjustment_types (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL
      )
     ''');
      print("✅ Tabla 'adjustment_types' verificada o creada");

      // Verificar si la columna adjustment_type_id ya existe en inventory_adjustments
      final res = await db.rawQuery("PRAGMA table_info(inventory_adjustments);");

      bool hasColumn = false;
      for (var col in res) {
        final colName = col['name'];
        if (colName != null && colName == 'adjustment_type_id') {
          hasColumn = true;
          break;
        }
      }

      if (!hasColumn) {
        await db.execute('''
        ALTER TABLE inventory_adjustments
        ADD COLUMN adjustment_type_id INTEGER REFERENCES adjustment_types(id)
      ''');
        print("✅ Columna 'adjustment_type_id' agregada a 'inventory_adjustments'");
      } else {
        print("ℹ️ La columna 'adjustment_type_id' ya existía, no se modificó.");
      }
    }


    if (oldVersion < 15) {
      await db.execute('ALTER TABLE sales ADD COLUMN customerName TEXT');
      await db.execute('ALTER TABLE sales ADD COLUMN transferId TEXT');
    }
    if (oldVersion < 16) {
      await db.execute('ALTER TABLE sales ADD COLUMN phone TEXT');
    }

    if (oldVersion < 17) {

      await db.execute('''
    CREATE TABLE IF NOT EXISTS guarantees(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      saleItemId INTEGER,
      productId INTEGER,
      date TEXT,
      warrantyType TEXT,
      customerName TEXT,
      customerPhone TEXT,
      FOREIGN KEY(saleItemId) REFERENCES sale_items(id),
      FOREIGN KEY(productId) REFERENCES products(id)
    )
  ''');

    }
    if (oldVersion < 18) {
      await db.execute('ALTER TABLE guarantees ADD COLUMN customerCI TEXT');
    }

    if (oldVersion < 21)
      {

        await db.execute('''
    CREATE TABLE product_costs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    productId INTEGER NOT NULL,      -- producto al que pertenece la ficha
    labor_cost REAL DEFAULT 0.0,     -- costo de mano de obra
    other_cost REAL DEFAULT 0.0,     -- otros costos (electricidad, envase, etc.)
    total_cost REAL DEFAULT 0.0,     -- suma de todos los costos
    FOREIGN KEY(productId) REFERENCES products(id)
);

  ''');
        await db.execute('''
    CREATE TABLE product_ingredients (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    productCostId INTEGER NOT NULL,  -- relación con la ficha de costo
    ingredientName TEXT NOT NULL,    -- nombre del ingrediente
    quantity REAL NOT NULL,          -- cantidad usada por unidad de producto
    unit TEXT,                       -- unidad (kg, L, pieza, etc.)
    cost REAL NOT NULL,              -- costo del ingrediente usado
    FOREIGN KEY(productCostId) REFERENCES product_costs(id)
);


  ''');
        await db.execute('''
   CREATE TABLE product_other_costs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    productCostId INTEGER NOT NULL,  -- relación con la ficha de costo
    name TEXT NOT NULL,              -- nombre del costo (Electricidad, Transporte, etc.)
    cost REAL NOT NULL,              -- valor de ese costo
    FOREIGN KEY(productCostId) REFERENCES product_costs(id)
);


  ''');

      }
    if (oldVersion < 26) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS  license(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          token TEXT,
          startDate TEX 
        )
      ''');

    }

    if (oldVersion < 27) {
      await db.execute('ALTER TABLE license ADD COLUMN startDate TEXT;');
    }

    if (oldVersion < 28) {
      await db.execute('ALTER TABLE license ADD COLUMN  days TEXT;');
    }
    if (oldVersion < 29) {
      await db.execute('ALTER TABLE license ADD COLUMN installId TEXT;');
    }

    if (oldVersion < 30) {
      // Renombrar tabla actual
      await db.execute('ALTER TABLE license RENAME TO license_old');

      // Crear nueva tabla sin AUTOINCREMENT
      await db.execute('''
      CREATE TABLE license(
        id INTEGER PRIMARY KEY,
        token TEXT,
        days TEXT,
        startDate TEXT,
        installId TEXT
      )
    ''');

      // Copiar datos existentes
      await db.execute('''
      INSERT INTO license(id, token, days, startDate, installId)
      SELECT id, token, days, startDate, installId
      FROM license_old
    ''');

      // Borrar tabla antigua
      await db.execute('DROP TABLE license_old');
    }

  }


  // ============================================================
  // BUSINESS INFO
  // ============================================================
  Future<Map<String, dynamic>?> getBusinessInfo() async {
    final db = await instance.database;
    final res = await db.query('business_info', limit: 1);
    return res.isNotEmpty ? res.first : null;
  }

  Future<int> insertOrUpdateBusinessInfo({
    required String name,
    String? address,
    String? phone,
    String? email,
    String? bankAccount,
    String? logoPath,
    String? qrCodePath,
    int? trialDays, // 👈 nuevo parámetro
  }) async {
    final db = await instance.database;
    final existing = await db.query('business_info', limit: 1);

    final data = {
      'name': name,
      'address': address ?? '',
      'phone': phone ?? '',
      'email': email ?? '',
      'bankAccount': bankAccount ?? '',
      'logoPath': logoPath,
      'qrCodePath': qrCodePath,
    };

    // 👇 solo incluir trial_days si se envía
    if (trialDays != null) {
      data['trial_days'] = trialDays.toString(); // ✅ convierte a String
    }

    if (existing.isEmpty) {
      return await db.insert('business_info', data);
    } else {
      final id = existing.first['id'];
      return await db.update(
        'business_info',
        data,
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> updateLogoPath(String logoPath) async {
    final db = await instance.database;
    final info = await getBusinessInfo();
    if (info != null) {
      await db.update(
        'business_info',
        {'logoPath': logoPath},
        where: 'id = ?',
        whereArgs: [info['id']],
      );
    }
  }

  Future<void> updateQrPath(String qrPath) async {
    final db = await instance.database;
    final info = await getBusinessInfo();
    if (info != null) {
      await db.update(
        'business_info',
        {'qrCodePath': qrPath},
        where: 'id = ?',
        whereArgs: [info['id']],
      );
    }
  }

  // ============================================================
  // USERS
  // ============================================================
  Future<int> insertUser(String username, String password, String role) async {
    final db = await instance.database;
    // Intentar insertar pero evitar excepción si ya existe
    return await db.insert(
      'users',
      {
        'username': username,
        'password': password,
        'role': role,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<Map<String, dynamic>?> getUser(
      String username, String password) async {
    final db = await instance.database;
    final res = await db.query(
      'users',
      where: 'username = ? AND password = ?',
      whereArgs: [username, password],
    );
    return res.isNotEmpty ? res.first : null;
  }

  /// Devuelve todos los usuarios excepto el admin por seguridad en la UI
  Future<List<Map<String, dynamic>>> getAllUsers() async {
    final db = await instance.database;
    return await db.query(
      'users',
      where: 'username != ?',
      whereArgs: ['admin'],
      orderBy: 'username ASC',
    );
  }

  Future<int> updateUser(
      int id, String username, String password, String role) async {
    final db = await instance.database;
    return await db.update(
      'users',
      {
        'username': username,
        'password': password,
        'role': role,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteUser(int id) async {
    final db = await instance.database;
    return await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  // ============================================================
  // CATEGORIES
  // ============================================================
  Future<List<Map<String, dynamic>>> getCategories() async {
    final db = await instance.database;
    return await db.query('categories', orderBy: 'name ASC');
  }

  Future<int> insertCategory(String name) async {
    final db = await instance.database;
    return await db.insert('categories', {'name': name});
  }

  Future<int> updateCategory(int id, String newName) async {
    final db = await instance.database;
    return await db.update(
      'categories',
      {'name': newName},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteCategory(int id) async {
    final db = await instance.database;
    return await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  // ============================================================
  // PRODUCTS
  // ============================================================
  Future<List<Map<String, dynamic>>> getAllProducts() async {
    final db = await database;

    final result = await db.rawQuery('''
    SELECT 
      p.id,
      p.name,
      p.price,
      p.cost,
      p.stock,
      p.barcode,
      p.imagePath,
      p.categoryId,
      p.unitId,
      c.name AS categoryName,
      u.name AS unitName
    FROM products p
    LEFT JOIN categories c ON p.categoryId = c.id
    LEFT JOIN units u ON p.unitId = u.id
    ORDER BY p.name COLLATE NOCASE ASC
  ''');

    return result;
  }

  Future<Map<String, dynamic>?> getProductByBarcode(String barcode) async {
    final db = await instance.database;
    final res =
        await db.query('products', where: 'barcode = ?', whereArgs: [barcode]);
    return res.isNotEmpty ? res.first : null;
  }

  Future<int> insertProduct({
    String? name,
    double? price,
    double? cost,
    int? stock,
    int? categoryId,
    int? unitId, // ✅ Nuevo parámetro
    String? barcode,
    String? imagePath,
  }) async {
    final db = await instance.database;
    return await db.insert(
      'products',
      {
        'name': name,
        'price': price,
        'cost': cost ?? 0.0,
        'stock': stock,
        'categoryId': categoryId,
        'unitId': unitId, // ✅ Guardar unidad
        'barcode': barcode,
        'imagePath': imagePath,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateProduct(
    int id,
    String name,
    double price,
    int stock,
    int categoryId, {
    String? barcode,
    String? imagePath,
    double? cost,
    int? unitId, // ✅ nuevo parámetro
  }) async {
    final db = await instance.database;
    final values = {
      'name': name,
      'price': price,
      'stock': stock,
      'categoryId': categoryId,
      'barcode': barcode,
      'imagePath': imagePath,
    };
    if (cost != null) values['cost'] = cost;
    if (unitId != null) values['unitId'] = unitId; // ✅ incluir unitId si existe
    if (barcode != null) values['barcode'] = barcode;
    if (imagePath != null) values['imagePath'] = imagePath;

    return await db.update(
      'products',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteProduct(int id) async {
    final db = await instance.database;
    return await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateProductCost(int productId, double newCost) async {
    final db = await instance.database;
    return await db.update(
      'products',
      {'cost': newCost},
      where: 'id = ?',
      whereArgs: [productId],
    );
  }

  // ============================================================
  // SALES (VENTAS)
  // ============================================================
  Future<int> insertSaleWithItems(
      int userId,
      double total,
      String date,
      List<Map<String, dynamic>> items, {
        String paymentType = 'Efectivo', // valor por defecto
        String? transferName,
        String? transferId,
        String? transferphone,
      }) async {
    final db = await instance.database;
    return await db.transaction((txn) async {
      final saleId = await txn.insert('sales', {
        'userId': userId,
        'total': total,
        'date': date,
        'payment_type': paymentType,
        'customerName': transferName, // ⚠ usar customerName
        'transferId': transferId,     // ⚠ usar transferId
        'phone':  transferphone,     // ⚠ usar transferId
      });

      for (var item in items) {
        await txn.insert('sale_items', {
          'saleId': saleId,
          'productId': item['productId'],
          'quantity': item['quantity'],
          'price': item['price'],
        });

        await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ?',
          [item['quantity'], item['productId']],
        );
      }
      return saleId;
    });
  }

  Future<List<Map<String, dynamic>>> getAllSales() async {
    final db = await instance.database;
    return await db.query('sales', orderBy: 'date DESC');
  }

  Future<List<Map<String, dynamic>>> getSalesByDateRange(
      DateTime start, DateTime end) async {
    final db = await database;

    // Asegurar que el formato sea ISO 8601 compatible con la DB
    final startIso = start.toIso8601String().split('T').first;
    final endIso = end.toIso8601String().split('T').first;

    // Incluir todo el rango del día
    final startStr = '${startIso}T00:00:00';
    final endStr = '${endIso}T23:59:59';

    print('🧩 Buscando ventas entre $startStr y $endStr');

    return await db.query(
      'sales',
      where: 'date BETWEEN ? AND ?',
      whereArgs: [startStr, endStr],
      orderBy: 'date DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getSalesByUser(int userId) async {
    final db = await instance.database;
    return await db.query(
      'sales',
      where: 'userId = ?',
      whereArgs: [userId],
      orderBy: 'date DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getSaleItems(int saleId) async {
    final db = await database;
    final result = await db.rawQuery('''
    SELECT si.*, 
           p.name AS product_name, 
           p.unitId, 
           u.name AS unit_name
    FROM sale_items si
    JOIN products p ON si.productId = p.id
    LEFT JOIN units u ON p.unitId = u.id
    WHERE si.saleId = ?
  ''', [saleId]);
    return result;
  }

  Future<List<Map<String, dynamic>>> getSaleDetails(int saleId) async {
    final db = await instance.database;
    final res = await db.rawQuery('''
      SELECT 
        si.id AS saleItemId,
        si.productId,
        p.name AS productName,
        p.barcode,
        si.quantity,
        si.price,
        p.imagePath AS imagePath,
        p.cost AS cost,
        (si.quantity * si.price) AS subtotal,
        u.name AS unit_name
      FROM sale_items si
      INNER JOIN products p ON si.productId = p.id
      LEFT JOIN units u ON p.unitId = u.id
      WHERE si.saleId = ?
    ''', [saleId]);
    return res;
  }

  // ============================================================
  // REPORTE DE VENTAS (PDF) & GANANCIAS
  // ============================================================
  Future<List<Map<String, dynamic>>> getSalesForReport({
    required DateTime start,
    required DateTime end,
  }) async {
    final db = await database;

    final startIso = start.toIso8601String().split('T').first;
    final endIso = end.toIso8601String().split('T').first;

    final startStr = '${startIso}T00:00:00';
    final endStr = '${endIso}T23:59:59';

    final result = await db.rawQuery('''
      SELECT 
        s.id AS saleId,
       strftime('%d/%m/%Y %H:%M', s.date)  AS saleDate,
        s.total AS saleTotal,
        s.date,
        si.quantity AS quantitySold,
        p.name AS productName,
        p.stock AS currentStock,
        p.cost AS cost,
        si.price AS salePrice
      FROM sales s
      INNER JOIN sale_items si ON s.id = si.saleId
      INNER JOIN products p ON si.productId = p.id
      WHERE s.date BETWEEN ? AND ?
      ORDER BY s.date DESC
    ''', [startStr, endStr]);

    return result;
  }

  Future<double> calculateProfitByDateRange(
      DateTime start, DateTime end) async {
    final db = await database;

    final startIso = start.toIso8601String();
    final endIso = end.toIso8601String();

    final result = await db.rawQuery('''
      SELECT SUM((si.price - COALESCE(p.cost,0)) * si.quantity) as profit
      FROM sale_items si
      INNER JOIN products p ON si.productId = p.id
      INNER JOIN sales s ON si.saleId = s.id
      WHERE s.date BETWEEN ? AND ?
    ''', [startIso, endIso]);

    final val = result.isNotEmpty ? result.first['profit'] : null;
    if (val == null) return 0.0;
    if (val is int) return val.toDouble();
    return val as double;
  }

  Future<double> getTotalProfit() async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT SUM((si.price - COALESCE(p.cost,0)) * si.quantity) as profit
      FROM sale_items si
      INNER JOIN products p ON si.productId = p.id
    ''');
    final val = result.isNotEmpty ? result.first['profit'] : null;
    if (val == null) return 0.0;
    if (val is int) return val.toDouble();
    return val as double;
  }

  // ============================================================
  // EXPORTAR / IMPORTAR XML
  // ============================================================
  Future<String> exportSalesToXML() async {
    final db = await instance.database;
    final sales = await db.query('sales');
    final builder = XmlBuilder();
    builder.element('sales', nest: () {
      for (var s in sales) {
        builder.element('sale', nest: () {
          builder.element('id', nest: s['id']);
          builder.element('userId', nest: s['userId']);
          builder.element('total', nest: s['total']);
          builder.element('date', nest: s['date']);
        });
      }
    });
    return builder.buildDocument().toXmlString(pretty: true);
  }

  Future<String> exportSalesToXMLRange(DateTime start, DateTime end) async {
    final db = await instance.database;
    final sales = await db.query(
      'sales',
      where: 'date BETWEEN ? AND ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
    );

    final builder = XmlBuilder();
    builder.element('sales', nest: () {
      for (var s in sales) {
        builder.element('sale', nest: () {
          builder.element('id', nest: s['id']);
          builder.element('userId', nest: s['userId']);
          builder.element('total', nest: s['total']);
          builder.element('date', nest: s['date']);
        });
      }
    });

    return builder.buildDocument().toXmlString(pretty: true);
  }

  Future<void> importSalesFromXML(String xmlContent) async {
    final db = await instance.database;
    final document = XmlDocument.parse(xmlContent);
    final sales = document.findAllElements('sale');

    // Inicia transacción para asegurar consistencia
    await db.transaction((txn) async {
      for (var s in sales) {
        final saleIdXml = s.findElements('id').isNotEmpty
            ? int.tryParse(s.findElements('id').first.text)
            : null;
        final userId = int.tryParse(s.findElements('userId').first.text) ?? 0;
        final total = double.tryParse(s.findElements('total').first.text) ?? 0.0;
        final date = s.findElements('date').first.text;

        // Evitar duplicados: busca venta con mismo id o mismo usuario+fecha+total
        final exists = await txn.query(
          'sales',
          where: 'id = ? OR (userId = ? AND date = ? AND total = ?)',
          whereArgs: [saleIdXml, userId, date, total],
        );

        if (exists.isNotEmpty) continue; // ya existe, saltar

        // Inserta la venta
        final newSaleId = await txn.insert('sales', {
          'userId': userId,
          'total': total,
          'date': date,
        });

        // Procesa items de la venta
        final items = s.findElements('item');
        for (var i in items) {
          final productId = int.tryParse(i.findElements('productId').first.text) ?? 0;
          final quantity = int.tryParse(i.findElements('quantity').first.text) ?? 1;
          final price = double.tryParse(i.findElements('price').first.text) ?? 0.0;

          await txn.insert('sale_items', {
            'saleId': newSaleId,
            'productId': productId,
            'quantity': quantity,
            'price': price,
          });

          // Reduce inventario del producto
          await txn.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ?',
            [quantity, productId],
          );
        }
      }
    });
  }

  Future<String> exportProductsToXML() async {
    final db = await instance.database;
    final products = await db.query('products');
    final builder = XmlBuilder();
    builder.element('products', nest: () {
      for (var p in products) {
        builder.element('product', nest: () {
          builder.element('id', nest: p['id']);
          builder.element('name', nest: p['name']);
          builder.element('barcode', nest: p['barcode']);
          builder.element('price', nest: p['price']);
          builder.element('cost', nest: p['cost']);
          builder.element('stock', nest: p['stock']);
          builder.element('categoryId', nest: p['categoryId']);
          builder.element('imagePath', nest: p['imagePath']);
        });
      }
    });
    return builder.buildDocument().toXmlString(pretty: true);
  }

  Future<void> importProductsFromXML(String xmlContent) async {
    final db = await instance.database;
    final document = XmlDocument.parse(xmlContent);
    final products = document.findAllElements('product');
    for (var p in products) {
      await db.insert(
        'products',
        {
          'name': p.findElements('name').first.text,
          'barcode': p.findElements('barcode').first.text,
          'price': double.tryParse(p.findElements('price').first.text) ?? 0.0,
          'cost': double.tryParse(p.findElements('cost').first.text) ?? 0.0,
          'stock': int.tryParse(p.findElements('stock').first.text) ?? 0,
          'categoryId':
              int.tryParse(p.findElements('categoryId').first.text) ?? 0,
          'imagePath': p.findElements('imagePath').isNotEmpty
              ? p.findElements('imagePath').first.text
              : null,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }
// ============================================================
// BACKUP / RESTORE
// ============================================================
  Future<String> backupDatabase({bool autoName = false}) async {
    try {
      final dbPath = await getDatabasesPath();
      final dbFile = File('$dbPath/$dbName');

      // 📁 Carpeta interna de la aplicación (segura, sin permisos)
      final appDir = await getApplicationDocumentsDirectory();

      // Subcarpeta "backups" dentro de la app
      final backupDir = Directory('${appDir.path}/backups');
      if (!await backupDir.exists()) {
        await backupDir.create(recursive: true);
      }

      // 🗓️ Nombre del archivo
      String fileName;
      if (autoName) {
        final now = DateTime.now();
        final formattedDate =
            "${now.year}-${_twoDigits(now.month)}-${_twoDigits(now.day)}_${_twoDigits(now.hour)}-${_twoDigits(now.minute)}-${_twoDigits(now.second)}";
        fileName = "backup_auto_$formattedDate.db";
      } else {
        fileName = "backup_salesnt.db";
      }

      final backupPath = '${backupDir.path}/$fileName';

      // 🧩 Copiar la base de datos
      await dbFile.copy(backupPath);

      return backupPath;
    } catch (e) {
      throw Exception('Error al crear el respaldo: $e');
    }
  }

// 🔹 Pequeña función auxiliar para formatear la fecha con dos dígitos
  String _twoDigits(int n) => n.toString().padLeft(2, '0');

  /// Restaura desde una ruta .db (por ejemplo, un respaldo interno)
  Future<void> restoreDatabase(String backupFilePath) async {
    try {
      final databasesPath = await getDatabasesPath();
      final dbPath = join(databasesPath, dbName);
      final backupDb = File(backupFilePath);

      if (!await backupDb.exists()) {
        throw Exception("No se encontró el archivo de respaldo: $backupFilePath");
      }

      // Cerrar DB abierta (si aplica)
      if (_database != null) {
        try {
          await _database!.close();
        } catch (_) {}
        _database = null;
      }

      // 📥 Copiar la base de datos desde el respaldo
      await backupDb.copy(dbPath);

      // Reabrir/Inicializar base de datos
      _database = await _initDB(dbName);
    } catch (e) {
      throw Exception("Error durante la restauración: $e");
    }
  }


  // ============================================================
  // Obtener una venta por su ID (info + detalles + usuario)
  // Devuelve un Map con keys: 'sale' (Map), 'details' (List<Map>)
  // ============================================================
  Future<Map<String, dynamic>?> getSaleById(int saleId) async {
    final db = await database;

    // Obtener la venta principal con usuario (si existe)
    final saleResult = await db.rawQuery('''
      SELECT s.id, s.total, strftime('%d/%m/%Y %H:%M', s.date) as date, s.userId, u.username
      FROM sales s
      LEFT JOIN users u ON s.userId = u.id
      WHERE s.id = ?
      LIMIT 1
    ''', [saleId]);

    if (saleResult.isEmpty) return null;
    final sale = saleResult.first;

    // Obtener los detalles (join con productos para obtener nombre, imagePath y stock actual)
    final details = await db.rawQuery('''
      SELECT
        si.id AS saleItemId,
        si.productId,
        p.name AS productName,
        p.barcode AS barcode,
        si.quantity,
        si.price,
        p.imagePath AS imagePath,
        p.stock AS currentStock,
        p.cost AS cost,
        (si.quantity * si.price) AS subtotal
      FROM sale_items si
      LEFT JOIN products p ON si.productId = p.id
      WHERE si.saleId = ?
    ''', [saleId]);

    return {
      'sale': sale,
      'details': details,
    };
  }

  // =======================================================
  // MÉTODOS PARA INFORMACIÓN DE LA EMPRESA (USADOS EN PDF)
  // =======================================================
  Future<String?> getCompanyLogoPath() async {
    final db = await database;
    final result =
        await db.query('business_info', columns: ['logoPath'], limit: 1);
    if (result.isNotEmpty) {
      return result.first['logoPath'] as String?;
    }
    return null;
  }

  Future<Map<String, dynamic>?> getCompanyInfo() async {
    final db = await database;
    final result = await db.query('business_info', limit: 1);
    if (result.isNotEmpty) {
      return result.first;
    }
    return null;
  }

  // ✅ Obtener usuario por ID
  Future<Map<String, dynamic>?> getUserById(int userId) async {
    final db = await database;
    final res = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
    );

    if (res.isNotEmpty) {
      return res.first;
    } else {
      return null;
    }
  }

  String formatDate(String isoDate) {
    try {
      final date = DateTime.parse(isoDate);
      return DateFormat('dd/MM/yyyy HH:mm').format(date);
    } catch (_) {
      return isoDate; // Si algo falla, se muestra el valor original
    }
  }

  // 📦 Obtener todas las categorías
  Future<List<Map<String, dynamic>>> getAllCategories() async {
    final db = await database;
    return await db.query('categories', orderBy: 'name ASC');
  }

  // ============================================================
  // DEVOLUCIONES (returns)
  // ============================================================
  Future<int> insertReturn({
    required int saleId,
    required int productId,
    required int quantity,
    required String type, // Ej: "Reintegrado" o "Roto"
    required String reason,
    required int userId,
    required double total,
    required String date,
  }) async {
    final db = await database;
    return await db.insert('returns', {
      'sale_id': saleId,
      'product_id': productId,
      'quantity': quantity,
      'type': type,
      'reason': reason,
      'user_id': userId,
      'total': total,
      'date': date,
    });
  }

  Future<int> insertReturnItem({
    required int returnId,
    required int productId,
    required int quantity,
    required double price,
    required String returnType,
    required bool restock,
  }) async {
    final db = await instance.database;
    final id = await db.insert('return_items', {
      'returnId': returnId,
      'productId': productId,
      'quantity': quantity,
      'price': price,
      'returnType': returnType,
      'restock': restock ? 1 : 0,
    });

    if (restock) {
      // devolver al stock
      await db.rawUpdate(
        'UPDATE products SET stock = stock + ? WHERE id = ?',
        [quantity, productId],
      );
    }

    return id;
  }

  Future<List<Map<String, dynamic>>> getAllReturns() async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT r.*, u.username
      FROM returns r
      LEFT JOIN users u ON r.userId = u.id
      ORDER BY r.date DESC
    ''');
  }

  Future<List<Map<String, dynamic>>> getReturnDetails(int returnId) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT ri.*, p.name AS productName, p.barcode
      FROM return_items ri
      LEFT JOIN products p ON ri.productId = p.id
      WHERE ri.returnId = ?
    ''', [returnId]);
  }

  // ============================================================
  // Clear / Utility
  // ============================================================
  Future<void> clearAllExceptAdmin() async {
    final db = await database;

    // Obtener todas las tablas, excepto las internas y la de usuarios
    final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name != 'users';");

    // Borrar todas las tablas
    for (var table in tables) {
      final tableName = table['name'] as String;
      await db.delete(tableName);
    }

    // Conservar solo el admin
    await db.delete('users', where: "username != ?", whereArgs: ['admin']);
  }

  /// 🔍 Buscar venta por código de barras de producto
  Future<Map<String, dynamic>?> getSaleByBarcode(String barcode) async {
    final db = await database;

    final result = await db.rawQuery('''
      SELECT s.*
      FROM sales s
      INNER JOIN sale_items si ON s.id = si.saleId
      INNER JOIN products p ON si.productId = p.id
      WHERE p.barcode = ?
      ORDER BY s.date DESC
      LIMIT 1
    ''', [barcode]);

    if (result.isNotEmpty) {
      return result.first;
    } else {
      return null;
    }
  }

  // 🔍 Buscar productos por nombre (para devoluciones o búsquedas manuales)
  Future<List<Map<String, dynamic>>> searchProductsByName(String query) async {
    final db = await database;
    return await db.query(
      'products',
      where: 'name LIKE ?',
      whereArgs: ['%$query%'],
      orderBy: 'name ASC',
    );
  }

// ==============================================
// === FUNCIONES PARA REPORTES ===
// ==============================================

  /// Obtiene el total de ventas (importe total) dentro de un rango de fechas.
  Future<double> getTotalSalesBetweenDates(DateTime start, DateTime end) async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT SUM(total) as totalSales
      FROM sales
      WHERE date BETWEEN ? AND ? 
    ''', [start.toIso8601String(), end.toIso8601String()]);

    final total = result.first['totalSales'];
    return total != null ? (total as num).toDouble() : 0.0;
  }

  /// Obtiene ventas diarias dentro de un rango, agrupadas por fecha.
  Future<List<Map<String, dynamic>>> getDailySales(
      DateTime start, DateTime end) async {
    final db = await database;
    return await db.rawQuery('''
      SELECT 
        date(date) as saleDate,
        SUM(total) as totalAmount
      FROM sales
      WHERE date BETWEEN ? AND ?
      GROUP BY date(date)
      ORDER BY date(date) DESC
    ''', [start.toIso8601String(), end.toIso8601String()]);
  }

  /// Top productos más vendidos dentro de un rango.
  Future<List<Map<String, dynamic>>> getTopProducts(
      DateTime start, DateTime end,
      {int limit = 10}) async {
    final db = await database;
    return await db.rawQuery('''
      SELECT 
        p.name as productName,
        SUM(s.quantity) as totalQuantity,
        SUM(s.total) as totalAmount
      FROM sale_items s
      INNER JOIN products p ON p.id = s.product_id
      INNER JOIN sales sa ON sa.id = s.sale_id
      WHERE sa.date BETWEEN ? AND ?
      GROUP BY p.id
      ORDER BY totalQuantity DESC
      LIMIT ?
    ''', [start.toIso8601String(), end.toIso8601String(), limit]);
  }

  /// Ventas por usuario (útil para control de desempeño en reportes).
  Future<List<Map<String, dynamic>>> getSalesByUserReport(
      DateTime start, DateTime end) async {
    final db = await database;
    return await db.rawQuery('''
    SELECT 
      u.username as userName,
      COUNT(s.id) as totalSales,
      SUM(s.total) as totalAmount
    FROM sales s
    INNER JOIN users u ON u.id = s.user_id
    WHERE s.date BETWEEN ? AND ?
    GROUP BY u.id
    ORDER BY totalAmount DESC
  ''', [start.toIso8601String(), end.toIso8601String()]);
  }

  Future<List<Map<String, dynamic>>> getSalesBetweenDates(
      DateTime start, DateTime end) async {
    final db = await database;
    return await db.rawQuery('''
    SELECT * FROM sales 
    WHERE date BETWEEN ? AND ? 
    ORDER BY date DESC
  ''', [start.toIso8601String(), end.toIso8601String()]);
  }

  Future<List<Map<String, dynamic>>> getReturnsBetweenDates(
      DateTime start, DateTime end) async {
    final db = await database;
    return await db.rawQuery('''
    SELECT * FROM returns 
    WHERE date BETWEEN ? AND ?
    ORDER BY date DESC
  ''', [start.toIso8601String(), end.toIso8601String()]);
  }

  Future<double> calculateTotalProfit(DateTime start, DateTime end) async {
    final db = await database;
    final result = await db.rawQuery('''
    SELECT SUM((si.price - p.cost) * si.quantity) AS profit
    FROM sale_items si
    JOIN sales s ON si.saleId = s.id
    JOIN products p ON si.productId = p.id
    WHERE s.date BETWEEN ? AND ? Order By s.date DESC
  ''', [start.toIso8601String(), end.toIso8601String()]);
    return result.first['profit'] != null
        ? (result.first['profit'] as num).toDouble()
        : 0.0;
  }

  Future<Map<String, dynamic>?> getSaleWithUser(int saleId) async {
    final db = await database;
    final result = await db.rawQuery('''
    SELECT s.*, u.username
    FROM sales s
    LEFT JOIN users u ON s.userId = u.id
    WHERE s.id = ?
  ''', [saleId]);

    if (result.isNotEmpty) {
      return result.first;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> getInventoryReportData() async {
    final db = await database;
    final result = await db.rawQuery('''
    SELECT c.name AS category_name,
           p.name AS product_name,
           p.barcode,
           p.cost,
           p.price,
           p.stock,
           u.name AS unit_name
    FROM products p
    LEFT JOIN categories c ON p.categoryId = c.id
    LEFT JOIN units u ON p.unitId = u.id 
    ORDER BY c.name, p.name
  ''');
    return result;
  }

// 2️⃣ Método para obtener todas las unidades
  Future<List<Map<String, dynamic>>> getAllUnits() async {
    final db = await database;
    return await db.query('units', orderBy: 'name');
  }

// 3️⃣ Método opcional para insertar una unidad
  Future<int> insertUnit(String name) async {
    final db = await database;
    return await db.insert('units', {'name': name});
  }

  Future<int> updateUnit(int id, String name) async {
    final db = await instance.database;
    return await db.update(
      'units',
      {'name': name},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

// Borrar unidad
  Future<int> deleteUnit(int id) async {
    final db = await instance.database;
    return await db.delete('units', where: 'id = ?', whereArgs: [id]);
  }

  Future<bool> canDeleteProduct(int productId) async {
    final db = await database;

    // Verificar si el producto tiene stock > 0
    final stockResult = await db.query(
      'products',
      columns: ['stock'],
      where: 'id = ?',
      whereArgs: [productId],
    );

    if (stockResult.isNotEmpty && (stockResult.first['stock'] as int) > 0) {
      return false;
    }

    // Verificar si el producto está en alguna venta
    final salesResult = await db.query(
      'sale_items',
      where: 'productId = ?',
      whereArgs: [productId],
    );

    if (salesResult.isNotEmpty) {
      return false;
    }

    return true;
  }

  Future<bool> hasProductsWithUnit(int unitId) async {
    final db = await database;
    final result = await db.query(
      'products',
      where: 'unitId = ?',
      whereArgs: [unitId],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  // Retorna true si se puede eliminar la unidad (no asociada a ningún producto)
  Future<bool> canDeleteUnit(int unitId) async {
    final db = await database;
    final result = await db.query(
      'products',
      where: 'unitId = ?',
      whereArgs: [unitId],
      limit: 1,
    );
    return result.isEmpty; // true = se puede eliminar, false = está asociada
  }

  Future<int> insertInventoryAdjustment({
    required int productId,
    required String productName,
    required double oldStock,
    required double newStock,
    required String reason,
    required int userId,
    required int? adjustmentTypeId,
  }) async {
    final db = await database;
    final values = {
      'product_id': productId,
      'product_name': productName,
      'old_stock': oldStock,
      'new_stock': newStock,
      'reason': reason,
      'user_id': userId,
      'adjustment_type_id': adjustmentTypeId,
      'date': DateTime.now().toIso8601String(),
    };
    return await db.insert('inventory_adjustments', values);
  }

// Devuelve un producto por su ID
  Future<Map<String, dynamic>> getProductById({required int id}) async {
    final db = await database;
    final result = await db.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (result.isNotEmpty) {
      return result.first;
    } else {
      throw Exception('Producto no encontrado');
    }
  }
  Future<List<Map<String, dynamic>>> getInventoryAdjustments({
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;
    String whereClause = '';
    List<String> args = [];

    if (startDate != null && endDate != null) {
      // Ajuste: convertir a DATETIME en SQLite y usar BETWEEN con tiempos
      whereClause = 'WHERE datetime(ia.date) BETWEEN datetime(?) AND datetime(?)';
      args = [startDate, endDate];
    }

    final result = await db.rawQuery('''
    SELECT 
     strftime('%d/%m/%Y %H:%M', ia.date) as date, 
      ia.product_name as productName, 
      u.username AS userName,
      at.name AS adjustmentTypeName,
      ia.old_stock as oldStock, 
      ia.new_stock as newStock, 
      ia.reason
    FROM inventory_adjustments ia
    LEFT JOIN users u ON ia.user_id = u.id
    LEFT JOIN adjustment_types at ON ia.adjustment_type_id = at.id
    $whereClause
    ORDER BY datetime(ia.date) DESC
  ''', args);

    return result;
  }

  Future<List<Map<String, dynamic>>> getSalesByPaymentType(
      String paymentType, DateTime startDate, DateTime endDate) async {
    final db = await database;

    // Formatear fechas para SQLite
    String start = startDate.toIso8601String();
    String end = endDate.toIso8601String();

    // Consulta correcta usando sale_items
    final result = await db.rawQuery('''
  SELECT
    s.transferId AS idTransferencia,
    s.customerName AS nombrePersona,
    s.phone as phonePersona,
    s.date,
    p.categoryId AS categoryId,
    c.name AS category,
    p.name AS product,
    si.quantity AS quantity,
    si.price AS price,
    (si.price - p.cost) * si.quantity AS profit,
    (si.price * si.quantity) AS total
  FROM sales s
  JOIN sale_items si ON si.saleId = s.id
  JOIN products p ON si.productId = p.id
  LEFT JOIN categories c ON p.categoryId = c.id
  WHERE s.payment_type = ? 
    AND date(s.date) >= date(?) AND date(s.date) <= date(?)
  ORDER BY s.date DESC
''', [paymentType, start, end]);

    return result;
  }


  Future<List<Map<String, dynamic>>> getProductByBarcodeC(String barcode) async {
    final db = await database;
    return await db.query('products', where: 'barcode = ?', whereArgs: [barcode]);
  }


  Future<List<Map<String, dynamic>>> getAdjustmentTypes() async {
    final db = await database;
    return await db.query('adjustment_types', orderBy: 'name');
  }

  Future<int> insertAdjustmentType(String name) async {
    final db = await database;
    return await db.insert(
      'adjustment_types',
      {'name': name},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<int> updateAdjustmentType(int id, String name) async {
    final db = await database;
    return await db.update(
      'adjustment_types',
      {'name': name},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteAdjustmentType(int id) async {
    final db = await database;
    return await db.delete(
      'adjustment_types',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
  Future<List<Map<String, dynamic>>> getAllAdjustmentTypes() async {
    final db = await database;
    return await db.query(
      'adjustment_types',
      orderBy: 'name ASC',
    );
  }
  Future<Map<String, dynamic>?> getProductByName(String name) async {
    final db = await database;
    final res = await db.query('products', where: 'name = ?', whereArgs: [name]);
    return res.isNotEmpty ? res.first : null;
  }

  Future<List<Map<String, dynamic>>> getTopProductsSales({
    required DateTime start,
    required DateTime end,
    int limit = 8,
  }) async {
    final db = await database;

    return await db.rawQuery('''
    SELECT
      p.id AS productId,
      p.name AS productName,
      p.imagePath,
      SUM(si.quantity) AS totalQuantity,
      SUM(si.price * si.quantity) AS totalAmount
    FROM sales s
    JOIN sale_items si ON si.saleId = s.id
    JOIN products p ON si.productId = p.id
    WHERE date(s.date) BETWEEN date(?) AND date(?)
    GROUP BY p.id
    ORDER BY totalQuantity DESC
    LIMIT ?
  ''', [start.toIso8601String(), end.toIso8601String(), limit]);
  }

  Future<Map<String, dynamic>?> getSaleByIdTicket(int saleId) async {
    final db = await instance.database;

    // Obtener datos de la venta
    final saleResult = await db.query(
      'sales',
      where: 'id = ?',
      whereArgs: [saleId],
    );

    if (saleResult.isEmpty) return null;

    // Obtener los productos de esa venta
    final itemsResult = await db.rawQuery('''
    SELECT si.quantity, si.price, p.name
    FROM sale_items si
    INNER JOIN products p ON si.productId = p.id
    WHERE si.saleId = ?
  ''', [saleId]);

    final sale = saleResult.first;

    return {
      'id': sale['id'],
      'date': sale['date'],
      'total': sale['total'],
      'payment_type': sale['payment_type'],
      'customerName': sale['customerName'],
      'transferId': sale['transferId'],
      'phone': sale['phone'],
      'items': itemsResult, // ✅ Aquí devolvemos la lista de productos
    };
  }

  Future<List<Map<String, dynamic>>> getAllInventoryAdjustmentTypes() async {
    final db = await database;
    return await db.query('adjustment_types');
  }



  // ----------------- Garantías -----------------
  Future<int> insertWarranty({
    required int productId,
    required String date,
    required String warrantyType,
    required String customerName,
    required String customerCI,
    required String customerPhone,
  }) async {
    final db = await database;
    return await db.insert(
      'guarantees',
      {
        'productId': productId,
        'date': date,
        'warrantyType': warrantyType,
        'customerName': customerName,
        'customerCI': customerCI,
        'customerPhone': customerPhone,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateWarranty(
      int id, {
        required int productId,
        required String date,
        required String warrantyType,
        required String customerName,
        required String customerPhone,
        required String customerCI,
      }) async {
    final db = await database;
    return await db.update(
      'guarantees',
      {
        'productId': productId,
        'date': date,
        'warrantyType': warrantyType,
        'customerName': customerName,
        'customerCI': customerCI,
        'customerPhone': customerPhone,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteWarranty(int id) async {
    final db = await database;
    return await db.delete(
      'guarantees',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, dynamic>>> getAllWarranties() async {
    final db = await database;
    return await db.query('guarantees', orderBy: 'date DESC');
  }

  Future<List<Map<String, dynamic>>> getWarrantiesByProduct(int productId) async {
    final db = await database;
    return await db.query(
      'guarantees',
      where: 'productId = ?',
      whereArgs: [productId],
    );
  }

  Future<List<Map<String, dynamic>>> getWarrantyByDateRange(DateTime start, DateTime end) async {
    final db = await database;
    final result = await db.rawQuery('''
    SELECT w.*, p.name AS productName
    FROM guarantees w
    LEFT JOIN products p ON w.productId = p.id
    WHERE date(w.date) BETWEEN ? AND ?
    ORDER BY w.date ASC
  ''', [start.toIso8601String(), end.toIso8601String()]);
    return result;
  }

// 📊 Obtener resumen de ventas del día o rango
  Future<Map<String, dynamic>> getDailyClosure({
    DateTime? from,
    DateTime? to,
    int? productId,
  }) async {
    final db = await instance.database;

    // Fechas normalizadas para SQLite
    final now = DateTime.now();
    final String fromDate = from != null
        ? DateFormat('yyyy-MM-dd').format(from)
        : DateFormat('yyyy-MM-dd').format(now);

    final String toDate = to != null
        ? DateFormat('yyyy-MM-dd').format(to)
        : DateFormat('yyyy-MM-dd').format(now);

    // WHERE base
    String whereClause = "date(s.date) BETWEEN ? AND ?";
    List<dynamic> whereArgs = [fromDate, toDate];

    // Filtro por producto
    if (productId != null) {
      whereClause += " AND si.productId = ?";
      whereArgs.add(productId);
    }

    // Ventas por productos
    final salesData = await db.rawQuery('''
    SELECT 
      p.id AS productId,
      p.name AS productName,
      SUM(si.quantity) AS totalSold,
      p.stock AS stock
    FROM sale_items si
    INNER JOIN products p ON p.id = si.productId
    INNER JOIN sales s ON s.id = si.saleId
    WHERE $whereClause
    GROUP BY p.id, p.name, p.stock
    ORDER BY p.name ASC
  ''', whereArgs);

    // Totales por tipo de pago
    final totals = await db.rawQuery('''
    SELECT payment_type, SUM(total) AS total
    FROM sales
    WHERE date(date) BETWEEN ? AND ?
    GROUP BY payment_type
  ''', [fromDate, toDate]);

    double efectivo = 0;
    double transferencia = 0;

    for (final row in totals) {
      final type = (row['payment_type'] ?? '').toString().toLowerCase();
      final total = (row['total'] ?? 0) as num;

      if (type.contains('efectivo') || type.contains('cash')) {
        efectivo += total.toDouble();
      } else if (type.contains('transfer')) {
        transferencia += total.toDouble();
      }
    }

    return {
      'salesData': salesData,
      'efectivo': efectivo,
      'transferencia': transferencia,
    };
  }


// 🔹 Obtener productos vendidos en un rango para llenar el ComboBox
  Future<List<Map<String, dynamic>>> getProductsSoldInRange({
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await instance.database;

    // Si no se seleccionó rango -> mostrar todos los productos vendidos alguna vez
    if (from == null || to == null) {
      return await db.rawQuery('''
      SELECT DISTINCT p.id, p.name
      FROM sale_items si
        INNER JOIN products p ON p.id = si.productId
        INNER JOIN sales s ON s.id = si.saleId
      ORDER BY p.name
    ''');
    }

    // Normalizar fechas a yyyy-MM-dd
    final String fromDate = DateFormat('yyyy-MM-dd').format(from);
    final String toDate = DateFormat('yyyy-MM-dd').format(to);

    final result = await db.rawQuery('''
    SELECT DISTINCT p.id, p.name
    FROM sale_items si
      INNER JOIN products p ON p.id = si.productId
      INNER JOIN sales s ON s.id = si.saleId
    WHERE date(s.date) BETWEEN ? AND ?
    ORDER BY p.name
  ''', [fromDate, toDate]);

    return result;
  }




  Future<String> getDatabasePath() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    return '${documentsDirectory.path}/$dbName';
  }

  Future<void> closeDatabase() async {
    final db = await instance.database;
    await db.close();
    _database = null; // opcional, para poder reabrirlo después
  }

  Future<void> reopenDatabase() async {
    _database = await database; // Fuerza reapertura
  }

  Future<int> insertBusinessInfo(Map<String, dynamic> info) async {
    final db = await instance.database;
    return await db.insert('business_info', info);
  }

  // Ficha de costo del producto elaborado
  // Obtener todas las fichas de costo con nombre de producto
  Future<List<Map<String, dynamic>>> getAllProductCosts() async {
    final db = await instance.database;
    final result = await db.rawQuery('''
    SELECT pc.id, pc.productId, pc.labor_cost, pc.other_cost, pc.total_cost, p.name as productName
    FROM product_costs pc
    LEFT JOIN products p ON pc.productId = p.id
    ORDER BY pc.id DESC
  ''');
    return result;
  }




// Eliminar ficha de costo
  Future<int> deleteProductCost(int id) async {
    final db = await instance.database;
    await db.delete('product_ingredients', where: 'productCostId = ?', whereArgs: [id]);
    await db.delete('product_other_costs', where: 'productCostId = ?', whereArgs: [id]);
    return await db.delete('product_costs', where: 'id = ?', whereArgs: [id]);
  }

// Ingredientes
  Future<int> insertIngredient({
    required int productCostId,
    required String ingredientName,
    double quantity = 0,
    String unit = '',
    double cost = 0,
  }) async {
    final db = await instance.database;
    return await db.insert('product_ingredients', {
      'productCostId': productCostId,
      'ingredient_name': ingredientName,
      'quantity': quantity,
      'unit': unit,
      'cost': cost,
    });
  }

// Otros costos
  Future<int> insertOtherCost({
    required int productCostId,
    required String name,
    double cost = 0,
  }) async {
    final db = await instance.database;
    return await db.insert('product_other_costs', {
      'productCostId': productCostId,
      'name': name,
      'cost': cost,
    });
  }

// Obtener ficha por ID
  Future<Map<String, dynamic>> getProductCostById(int id) async {
    final db = await instance.database;
    final res = await db.query('product_costs', where: 'id = ?', whereArgs: [id]);
    return res.first;
  }

// Obtener ingredientes por costId
  Future<List<Map<String, dynamic>>> getIngredientsByCostId(int costId) async {
    final db = await instance.database;
    return await db.query('product_ingredients', where: 'productCostId = ?', whereArgs: [costId]);
  }

// Obtener otros costos por costId
  Future<List<Map<String, dynamic>>> getOtherCostsByCostId(int costId) async {
    final db = await instance.database;
    return await db.query('product_other_costs', where: 'productCostId = ?', whereArgs: [costId]);
  }

// Eliminar ingredientes y otros costos
  Future<void> deleteIngredientsByCostId(int costId) async {
    final db = await instance.database;
    await db.delete('product_ingredients', where: 'productCostId = ?', whereArgs: [costId]);
  }

  Future<void> deleteOtherCostsByCostId(int costId) async {
    final db = await instance.database;
    await db.delete('product_other_costs', where: 'productCostId = ?', whereArgs: [costId]);
  }

  // =========================================================
  // Insertar nueva ficha de costo
  Future<int> insertProductCost({
    required int productId,
    required double laborCost,
    required double totalCost,
    List<Map<String, dynamic>>? ingredients,
    List<Map<String, dynamic>>? otherCosts,
  }) async {
    final db = await instance.database;

    // Calcular total de otros costos automáticamente
    double otherCostTotal = 0;
    if (otherCosts != null) {
      otherCostTotal = otherCosts.fold(0, (sum, o) => sum + (o['cost'] ?? 0));
    }

    // Insertar la ficha principal
    int id = await db.insert('product_costs', {
      'productId': productId,
      'labor_cost': laborCost,
      'other_cost': otherCostTotal,
      'total_cost': totalCost,
    });

    // Ingredientes
    if (ingredients != null) {
      for (var ing in ingredients) {
        await db.insert('product_ingredients', {
          'productCostId': id,
          'ingredientName': ing['name'],
          'quantity': ing['quantity'],
          'unit': ing['unit'],
          'cost': ing['cost'],
        });
      }
    }

    // Otros costos
    if (otherCosts != null) {
      for (var o in otherCosts) {
        await db.insert('product_other_costs', {
          'productCostId': id,
          'name': o['name'],
          'cost': o['cost'],
        });
      }
    }

    return id;
  }

  // =========================================================
  // Actualizar ficha de costo
  Future<void> updateProductCosto({
    required int id,
    required double laborCost,
    required double totalCost,
    List<Map<String, dynamic>>? ingredients,
    List<Map<String, dynamic>>? otherCosts,
  }) async {
    final db = await instance.database;

    // Calculamos total de otros costos
    double otherCostTotal = 0;
    if (otherCosts != null) {
      otherCostTotal = otherCosts.fold(0, (sum, o) => sum + (o['cost'] ?? 0));
    }

    await db.update(
      'product_costs',
      {
        'labor_cost': laborCost,
        'other_cost': otherCostTotal,
        'total_cost': totalCost,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    // Ingredientes
    if (ingredients != null) {
      await db.delete('product_ingredients', where: 'productCostId = ?', whereArgs: [id]);
      for (var ing in ingredients) {
        await db.insert('product_ingredients', {
          'productCostId': id,
          'ingredientName': ing['name'],
          'quantity': ing['quantity'],
          'unit': ing['unit'],
          'cost': ing['cost'],
        });
      }
    }

    // Otros costos
    if (otherCosts != null) {
      await db.delete('product_other_costs', where: 'productCostId = ?', whereArgs: [id]);
      for (var o in otherCosts) {
        await db.insert('product_other_costs', {
          'productCostId': id,
          'name': o['name'],
          'cost': o['cost'],
        });
      }
    }


    // Otros costos
    if (otherCosts != null) {
      await db.delete('product_other_costs', where: 'productCostId = ?', whereArgs: [id]);
      for (var o in otherCosts) {
        await db.insert('product_other_costs', {
          'productCostId': id,
          'name': o['name'],
          'cost': o['cost'],
        });
      }
    }


  }

  // =========================================================
  // Obtener ficha de costo por id
  Future<Map<String, dynamic>?> getProductCost(int id) async {
    final db = await instance.database;

    final costRow = await db.query('product_costs', where: 'id = ?', whereArgs: [id]);
    if (costRow.isEmpty) return null;

    final cost = costRow.first;

    // Ingredientes
    final ingRows = await db.query('product_ingredients', where: 'productCostId = ?', whereArgs: [id]);
    final ingredients = ingRows.map((e) => {
      'name': e['ingredientName'],
      'quantity': e['quantity'],
      'unit': e['unit'],
      'cost': e['cost'],
    }).toList();

    // Otros costos
    final otherRows = await db.query('product_other_costs', where: 'productCostId = ?', whereArgs: [id]);
    final otherCosts = otherRows.map((e) => {
      'name': e['name'],
      'value': e['cost'],
    }).toList();

    return {
      'id': cost['id'],
      'productId': cost['productId'],
      'labor_cost': cost['labor_cost'],
      'other_cost': cost['other_cost'],
      'total_cost': cost['total_cost'],
      'ingredients': ingredients,
      'other_costs': otherCosts,
    };
  }

 // =========================================================


// Ingredientes de una ficha de costo
  Future<List<Map<String, dynamic>>> getProductIngredients(int productCostId) async {
    final db = await instance.database;
    return await db.query(
      'product_ingredients',
      where: 'productCostId = ?',
      whereArgs: [productCostId],
    );
  }

// Otros costos de una ficha de costo
  Future<List<Map<String, dynamic>>> getProductOtherCosts(int productCostId) async {
    final db = await instance.database;
    return await db.query(
      'product_other_costs',
      where: 'productCostId = ?',
      whereArgs: [productCostId],
    );
  }


// Insertar ingrediente
  Future<int> insertProductIngredient({
    required int productCostId,
    required String name,
    required double quantity,
    String? unit,
    required double cost,
  }) async {
    final db = await instance.database;
    return await db.insert('product_ingredients', {
      'productCostId': productCostId,
      'ingredientName': name,
      'quantity': quantity,
      'unit': unit,
      'cost': cost,
    });
  }

// Insertar otro costo
  Future<int> insertProductOtherCost({
    required int productCostId,
    required String name,
    required double cost,
  }) async {
    final db = await instance.database;
    return await db.insert('product_other_costs', {
      'productCostId': productCostId,
      'name': name,
      'cost': cost,
    });
  }



  /// Guardar token de licencia
  /// Guardar token de licencia
  Future<void> saveLicenseToken(
      String token, {
        required DateTime startDate,
        int? days,
        required String installId, // <--- incluir InstallID
      }) async {
    final db = await database;

    final data = {
      'id': 1,  // siempre el mismo registro
      'token': token,
      'startDate': startDate.toIso8601String(),
      'days': days,
      'installId': installId,   // <--- aquí se guarda
    };

    await db.insert(
      'license',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace, // reemplaza el registro con id=1
    );
  }

  /// Obtiene solo el token de la licencia
  Future<String?> getLicenseToken() async {
    final db = await database;
    try {
      final result = await db.query(
        'license',
        columns: ['token'],
        limit: 1,
      );
      return result.isNotEmpty ? result.first['token'] as String? : null;
    } catch (e) {
      print('Error al obtener token de licencia: $e');
      return null;
    }
  }

  /// Obtiene información completa de la licencia: token y fecha de inicio
  Future<Map<String, dynamic>> getLicenseInfo() async {
    final db = await database;
    try {
      final res = await db.query('license', limit: 1);
      if (res.isEmpty) return {};

      final token = res.first['token']?.toString(); // ✅ seguro
      final startDateStr = res.first['startDate']?.toString();

      if (token == null || startDateStr == null) {
        return {}; // No hay licencia válida
      }

      DateTime? startDate;
      if (startDateStr.isNotEmpty) {
        startDate = DateTime.tryParse(startDateStr);
      }

      return {
        'token': token,
        'startDate': startDate,
      };
    } catch (e) {
      print('Error al obtener info de licencia: $e');
      return {};
    }
  }



  Future<void> insertOrUpdateLicense({
    required String token,
    required String installId,
    required int days,
    DateTime? startDate,
  }) async {
    final db = await database;

    final data = {
      'token': token,
      'installId': installId,
      'days': days.toString(),
      'startDate': startDate?.toIso8601String() ?? DateTime.now().toIso8601String(),
    };

   // final existing = await db.query('license', where: 'id = ?', whereArgs: [1]);

   // if (existing.isNotEmpty) {
      // ✅ UPDATE en lugar de INSERT
      await db.update('license', data, where: 'id = ?', whereArgs: [1]);
 //   } else {
      // ✅ INSERT con id=1
  //    await db.insert('license', {...data, 'id': 1});
   // }
  }




  Future<int> getLicenseDaysRemaining() async {
    final db = await database;
    final result = await db.query('license', limit: 1);

    if (result.isEmpty) return 0;

    final row = result.first;

    // days viene como TEXT → convertir seguro
    final days = int.tryParse(row['days']?.toString() ?? '0') ?? 0;

    final startDateString = row['startDate']?.toString() ?? '';
    final startDate = DateTime.tryParse(startDateString);

    if (startDate == null) return 0;

    final now = DateTime.now();
    final difference = now.difference(startDate).inDays;

    final remaining = days - difference;
    return remaining < 0 ? 0 : remaining;
  }

// Obtener el Install ID
  Future<void> saveInstallId(String id) async {
    final db = await database;

    // Revisar si existe algún registro
    final existingList = await db.query('license');

    if (existingList.isEmpty) {
      // No hay registros, insertar uno nuevo
      await db.insert('license', {'installId': id});
    } else if (existingList.length == 1) {
      // Solo hay un registro, actualizar solo el installId sin tocar los demás campos
      final existing = existingList[0];
      await db.update(
        'license',
        {'installId': id},
        where: 'id = ?',
        whereArgs: [existing['id']],
      );
    } else {
      // Hay más de un registro, mantener solo el primero y actualizar su installId
      final first = existingList[0];
      await db.update(
        'license',
        {'installId': id},
        where: 'id = ?',
        whereArgs: [first['id']],
      );

      // Borrar los registros duplicados restantes
      for (int i = 1; i < existingList.length; i++) {
        await db.delete(
          'license',
          where: 'id = ?',
          whereArgs: [existingList[i]['id']],
        );
      }
    }
  }




  Future<String?> getInstallId() async {
    final db = await database;
    final res = await db.query(
      'license',
      columns: ['installId'],
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );
    if (res.isEmpty) return null;
    return res.first['installId'] as String?;
  }


  Future<void> clearLicenseTable() async {
    final db = await database;
    await db.delete('license'); // borra todos los registros
  }

// Devuelve todos los registros de la tabla 'license'
  Future<List<Map<String, dynamic>>> getAllLicenses() async {
    final db = await database;
    return await db.query('license', orderBy: 'id ASC');
  }

// Elimina un registro específico por su id
  Future<void> deleteLicense(int id) async {
    final db = await database;
    await db.delete('license', where: 'id = ?', whereArgs: [id]);
  }

}


