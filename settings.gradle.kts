// Named so that Vidi can include this build as a composite one: without it
// Gradle derives the name from the checkout folder, which changes the
// generated type-safe accessors and the buildscript classpath with it.
rootProject.name = "mpv-android-vidi"

include(":lib")

include(":app")
