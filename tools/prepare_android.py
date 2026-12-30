"""Install the pinned Godot Gradle template and Galatama plugin without committing generated files."""
from pathlib import Path
import sys, zipfile, shutil, re
root=Path(__file__).resolve().parents[1]
android=root/"client/android"
build=android/"build"
version="4.5.2.stable"
templates=Path.home()/("Library/Application Support/Godot" if sys.platform=="darwin" else ".local/share/godot")/"export_templates"/version
archive=Path(sys.argv[1]) if len(sys.argv)>1 else templates/"android_source.zip"
if not build.exists():
    with zipfile.ZipFile(archive) as src:
        src.extractall(build)
    (build/"gradlew").chmod(0o755)
    (android/".build_version").write_text(version)
    (build/".gdignore").touch()
elif (android/".build_version").read_text().strip()!=version:
    sys.exit("Use a clean Godot 4.5.2 Android template.")
def patch(file,old,new):
    path=build/file
    contents=path.read_text()
    if new in contents: return
    if contents.count(old)!=1: sys.exit(f"Unexpected template in {path}")
    path.write_text(contents.replace(old,new))
patch("config.gradle","androidGradlePlugin: '8.6.1'","androidGradlePlugin: '8.10.1'")
patch("config.gradle","compileSdk         : 35","compileSdk         : 36")
patch("config.gradle","targetSdk          : 35","targetSdk          : 36")
patch("gradle.properties","android.enableJetifier=true","android.enableJetifier=false\norg.gradle.workers.max=3")
patch("build.gradle","dependencies {",'''dependencies {
    implementation "com.google.android.gms:play-services-ads:25.6.0"
    implementation "com.google.android.ump:user-messaging-platform:4.0.0"
    implementation "com.android.billingclient:billing:9.1.0"
    implementation "androidx.credentials:credentials:1.5.0"
    implementation "androidx.credentials:credentials-play-services-auth:1.5.0"
    implementation "com.google.android.libraries.identity.googleid:googleid:1.1.1"''')
snippet=(android/"admob_manifest_snippet.xml").read_text()
app_id=re.search(r'ca-app-pub-\d+~\d+',snippet).group()
patch("AndroidManifest.xml","        <profileable",f'''        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="{app_id}" />
        <meta-data android:name="org.godotengine.plugin.v2.Galatama" android:value="com.godot.game.Galatama" />
        <profileable''')
for file in (root/"platform/android").glob("*.java"):
    shutil.copyfile(file,build/"src/com/godot/game"/file.name)
print("Gradle project ready",build)
