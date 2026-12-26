pluginManagement {
    // Share convention plugins via composite build so modules declare clean plugin aliases.
    includeBuild("build-logic")

    repositories {
        google {
            content {
                includeGroupByRegex("androidx.*")
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)

    repositories {
        google {
            content {
                includeGroupByRegex("androidx.*")
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
            }
        }
        mavenCentral()
    }
}

rootProject.name = "SctvDl"

// Enables type-safe project references such as projects.core.model across module build scripts.
enableFeaturePreview("TYPESAFE_PROJECT_ACCESSORS")

// Application entry module
include(":app")

// Core infrastructure and pure-JVM domain modules
include(":core:model")
include(":core:network")
include(":core:database")
include(":core:datastore")
include(":core:data")
include(":core:download")
include(":core:player")
include(":core:designsystem")

// Strictly isolated feature modules (features never depend on each other)
include(":feature:home")
include(":feature:bookmarks")
include(":feature:watch")
include(":feature:search")
include(":feature:downloads")
include(":feature:history")
include(":feature:settings")
