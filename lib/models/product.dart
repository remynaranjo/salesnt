class Product {
  final int? id;
  final String name;
  final double price;
  final int stock; // 👈 aquí está 'stock'
  final int categoryId;

  Product({
    this.id,
    required this.name,
    required this.price,
    required this.stock,
    required this.categoryId,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'],
      name: map['name'],
      price: map['price'] is int ? (map['price'] as int).toDouble() : map['price'],
      stock: map['stock'] ?? 0,
      categoryId: map['categoryId'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'price': price,
      'stock': stock,
      'categoryId': categoryId,
    };
  }
}
