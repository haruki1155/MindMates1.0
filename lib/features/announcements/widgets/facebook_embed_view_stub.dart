import 'package:flutter/material.dart';
import '../models/announcement.dart';
import 'facebook_embed_view.dart';

Widget buildPlatformFacebookEmbed({
  required String embedUrl,
  required String sourceUrl,
  required AnnouncementEmbedType embedType,
  required double height,
  VoidCallback? onOpenExternal,
}) => FacebookEmbedFallbackCard(
  embedType: embedType,
  sourceUrl: sourceUrl,
  message: 'Tap Open on Facebook to view this post.',
  onOpenExternal: onOpenExternal,
);
