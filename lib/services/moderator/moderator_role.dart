/// Three-state role enum used by the moderator gate. Split from
/// `moderator_auth_service.dart` so the gate widget can import it
/// without dragging the entire service file.
library;

enum ModeratorRole { signedOut, denied, moderator }
