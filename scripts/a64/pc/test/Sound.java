import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;
import android.media.ToneGenerator;
import java.io.RandomAccessFile;

/** The 4.2.2 audio path without an app: a ToneGenerator beep, then a 16 bit PCM WAV file through AudioTrack.
 *  usage: CLASSPATH=sound.jar app_process /system/bin Sound FILE.wav   (make-test.sh makes sound.jar and the file) */
public class Sound {
    public static void main(String[] args) throws Exception {
        ToneGenerator tone = new ToneGenerator(AudioManager.STREAM_MUSIC, 100);
        System.out.println("tone: " + tone.startTone(ToneGenerator.TONE_DTMF_5, 1000));
        Thread.sleep(1500);
        tone.release();
        RandomAccessFile f = new RandomAccessFile(args[0], "r");
        byte[] head = new byte[44];
        f.readFully(head);
        int channels = head[22], rate = (head[24] & 255) | (head[25] & 255) << 8 | (head[26] & 255) << 16;
        byte[] pcm = new byte[(int) f.length() - 44];
        f.readFully(pcm);
        int mask = channels == 1 ? AudioFormat.CHANNEL_OUT_MONO : AudioFormat.CHANNEL_OUT_STEREO;
        int min = AudioTrack.getMinBufferSize(rate, mask, AudioFormat.ENCODING_PCM_16BIT);
        AudioTrack t = new AudioTrack(AudioManager.STREAM_MUSIC, rate, mask, AudioFormat.ENCODING_PCM_16BIT, min * 2, AudioTrack.MODE_STREAM);
        System.out.println("track: state " + t.getState() + ", " + rate + " Hz, " + channels + " ch, " + pcm.length + " bytes");
        t.play();
        System.out.println("written: " + t.write(pcm, 0, pcm.length));
        Thread.sleep(500);
        System.out.println("head position (frames): " + t.getPlaybackHeadPosition());
        t.stop();
        t.release();
        System.exit(0);
    }
}
