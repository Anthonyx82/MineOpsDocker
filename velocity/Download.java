// Descargador mínimo (la imagen eclipse-temurin no trae curl/wget): java Download.java <url> <fichero>
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;

public class Download {
    public static void main(String[] a) throws Exception {
        Path part = Path.of(a[1] + ".part");
        HttpResponse<Path> r = HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NORMAL).build()
            .send(HttpRequest.newBuilder(URI.create(a[0])).build(), HttpResponse.BodyHandlers.ofFile(part));
        if (r.statusCode() != 200) { Files.deleteIfExists(part); System.err.println("HTTP " + r.statusCode()); System.exit(1); }
        Files.move(part, Path.of(a[1]), StandardCopyOption.REPLACE_EXISTING);
        System.out.println("Descargado " + a[1]);
    }
}
