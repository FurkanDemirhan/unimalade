import android.net.ConnectivityManager;
import android.os.ServiceManager;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;

/** What apps see of the network: ConnectivityManager's answer, a name lookup (bionic, through netd) and a page.
 *  usage: CLASSPATH=sound.jar app_process /system/bin Net [URL] */
public class Net {
    public static void main(String[] args) throws Exception {
        android.net.IConnectivityManager cm = android.net.IConnectivityManager.Stub.asInterface(ServiceManager.getService("connectivity"));
        System.out.println("active network: " + cm.getActiveNetworkInfo());
        URL u = new URL(args.length > 0 ? args[0] : "https://example.com/");
        System.out.println(u.getHost() + " = " + InetAddress.getByName(u.getHost()).getHostAddress());
        HttpURLConnection c = (HttpURLConnection) u.openConnection();
        System.out.println("HTTP " + c.getResponseCode() + ", " + c.getContentLength() + " bytes");
        System.exit(0);
    }
}
