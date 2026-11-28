# Four separate databases on the device

User data, the story index, the dictionary and the app log are four SQLite databases, and only the user database is exported and imported (OFF-34, ARQ-23, ARQ-70, AJU-05). A single database would have allowed joins across them, but separate files let a content update replace the dictionary or rewrite the story index without ever touching what the learner did, and make export a file copy.
