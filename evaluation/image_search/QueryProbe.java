import com.loccoc.post_service.service.ObjectQuery;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.TreeSet;

/** Sends only the user's query to the same parser used by Post. */
class QueryProbe {
  public static void main(String[] args) throws Exception {
    try (var input = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8))) {
      String query;
      while ((query = input.readLine()) != null) {
        System.out.println(String.join("|", new TreeSet<>(ObjectQuery.parse(query))));
      }
    }
  }
}
