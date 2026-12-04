/// Model for a live streaming television or sports channel.
class LiveChannel {
  const LiveChannel({
    required this.id,
    required this.name,
    required this.url,
    this.logo,
    this.group,
    this.category,
    this.country,
    this.headers = const <String, String>{},
    this.isFavorite = false,
  });

  final String id;
  final String name;
  final String url;
  final String? logo;
  final String? group;
  final String? category;
  final String? country;
  final Map<String, String> headers;
  final bool isFavorite;

  bool get isSports {
    final String g = (group ?? '').toLowerCase();
    final String c = (category ?? '').toLowerCase();
    final String n = name.toLowerCase();
    return g.contains('sport') ||
        c.contains('sport') ||
        n.contains('sports') ||
        n.contains('cricket') ||
        n.contains('football') ||
        n.contains('fifa');
  }

  LiveChannel copyWith({
    String? id,
    String? name,
    String? url,
    String? logo,
    String? group,
    String? category,
    String? country,
    Map<String, String>? headers,
    bool? isFavorite,
  }) {
    return LiveChannel(
      id: id ?? this.id,
      name: name ?? this.name,
      url: url ?? this.url,
      logo: logo ?? this.logo,
      group: group ?? this.group,
      category: category ?? this.category,
      country: country ?? this.country,
      headers: headers ?? this.headers,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'url': url,
        'logo': logo,
        'group': group,
        'category': category,
        'country': country,
        'headers': headers,
        'isFavorite': isFavorite,
      };

  factory LiveChannel.fromJson(Map<String, dynamic> json) => LiveChannel(
        id: json['id'] as String? ?? json['url'] as String,
        name: json['name'] as String? ?? 'Channel',
        url: json['url'] as String,
        logo: json['logo'] as String?,
        group: json['group'] as String?,
        category: json['category'] as String?,
        country: json['country'] as String?,
        headers: (json['headers'] as Map<String, dynamic>?)?.map(
              (String k, dynamic v) => MapEntry<String, String>(k, v.toString()),
            ) ??
            const <String, String>{},
        isFavorite: json['isFavorite'] as bool? ?? false,
      );
}
