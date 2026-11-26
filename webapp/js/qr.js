/* Exposes the bundled QR encoder to the classic pairing script. Kept in an
   external module so the strict script-src CSP still allows it. */
import qrcode from '../vendor/qrcode-min.js';
window.DhaddaQR = qrcode;
