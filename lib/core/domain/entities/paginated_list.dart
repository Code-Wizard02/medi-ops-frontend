class PaginatedList<T> {
  const PaginatedList({
    required this.items,
    this.nextToken,
  });

  final List<T> items;
  final String? nextToken;

  bool get hasMore => nextToken != null;

  PaginatedList<T> copyWith({
    List<T>? items,
    String? nextToken,
  }) {
    return PaginatedList<T>(
      items: items ?? this.items,
      nextToken: nextToken ?? this.nextToken,
    );
  }
}