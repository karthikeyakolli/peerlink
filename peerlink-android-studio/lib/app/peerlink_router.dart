import '../core/models/file_ref.dart';

/// Central Typed Route Table for PeerLink Unified Application.
/// Strictly enforces Core Rule 2: Every operation has an output contract
/// and every navigation transition has strongly typed arguments.
sealed class PeerLinkRoute {
  const PeerLinkRoute();
}

class HomeRoute extends PeerLinkRoute {
  const HomeRoute();
}

class BrowseRoute extends PeerLinkRoute {
  final int initialSubDomain; // 0: File Manager, 1: Media Hub, 2: Document Studio
  final String? initialFolder;
  final FileCategory? categoryFilter;
  const BrowseRoute({
    this.initialSubDomain = 0,
    this.initialFolder,
    this.categoryFilter,
  });
}

class MediaHubRoute extends PeerLinkRoute {
  final int initialTab; // 0: All, 1: Photos, 2: Videos, 3: Audio, 4: Documents
  final String? initialMediaId;
  const MediaHubRoute({this.initialTab = 0, this.initialMediaId});
}

class DocumentStudioRoute extends PeerLinkRoute {
  final int initialDestination; // 0: Home, 1: All Tools, 2: Documents
  final List<String>? initialImagePaths;
  final String? initialPdfPath;
  final String? targetToolId;
  const DocumentStudioRoute({
    this.initialDestination = 0,
    this.initialImagePaths,
    this.initialPdfPath,
    this.targetToolId,
  });
}

class ShareRoute extends PeerLinkRoute {
  final List<String> initialPaths;
  final String? targetPeerId;
  const ShareRoute({this.initialPaths = const [], this.targetPeerId});
}

class SpacesRoute extends PeerLinkRoute {
  final String? spaceId;
  final bool openCreateDialog;
  const SpacesRoute({this.spaceId, this.openCreateDialog = false});
}

class DevicesRoute extends PeerLinkRoute {
  final String? targetDeviceId;
  final bool openPairing;
  const DevicesRoute({this.targetDeviceId, this.openPairing = false});
}

class ActivityRoute extends PeerLinkRoute {
  final int initialTab; // 0: Active, 1: Completed, 2: Problems
  const ActivityRoute({this.initialTab = 0});
}

class SearchRoute extends PeerLinkRoute {
  final String? initialQuery;
  final String? initialScope;
  const SearchRoute({this.initialQuery, this.initialScope});
}

class SettingsRoute extends PeerLinkRoute {
  final String? targetSection;
  const SettingsRoute({this.targetSection});
}
