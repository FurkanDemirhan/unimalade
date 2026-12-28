/* The vendor hooks Android's wpa_supplicant wants from a private library (BOARD_WPA_SUPPLICANT_PRIVATE_LIB). Plain nl80211
 * hardware has none: the driver command fails, the P2P power settings are not supported. */
int wpa_driver_nl80211_driver_cmd(void* priv, char* cmd, char* buf, unsigned long len) { return -1; }
int wpa_driver_set_p2p_noa(void* priv, unsigned char count, int start, int duration) { return 0; }
int wpa_driver_get_p2p_noa(void* priv, unsigned char* buf, unsigned long len) { return 0; }
int wpa_driver_set_p2p_ps(void* priv, int legacy_ps, int opp_ps, int ctwindow) { return 0; }
int wpa_driver_set_ap_wps_p2p_ie(void* priv, const void* beacon, const void* proberesp, const void* assocresp) { return 0; }
