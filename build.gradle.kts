plugins {
    java
    id("io.quarkus")
}

repositories {
    mavenCentral()
    mavenLocal()
}

val quarkusPlatformGroupId: String by project
val quarkusPlatformArtifactId: String by project
val quarkusPlatformVersion: String by project

dependencies {
    implementation(enforcedPlatform("$quarkusPlatformGroupId:$quarkusPlatformArtifactId:$quarkusPlatformVersion"))
    implementation(libs.quarkus.mcp.server.stdio)
    implementation(libs.quarkus.config.yaml) // reads the external YAML config, step 10
    testImplementation(libs.quarkus.junit5)
    testImplementation(libs.assertj.core)
}

group = "com.xq"
version = "0.1.0-SNAPSHOT"

// Java 25 via options.release, no java { toolchain { ... } } block
tasks.withType<JavaCompile>().configureEach {
    options.encoding = "UTF-8"
    options.compilerArgs.add("-parameters")
    options.release.set(25)
}

tasks.test {
    systemProperty("java.util.logging.manager", "org.jboss.logmanager.LogManager")
    useJUnitPlatform {
        if (project.hasProperty("skipDbTests")) excludeTags("db")
    }
}
