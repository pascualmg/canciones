// CLASE 1, paso 1: solo el bombo. Cuenta 1, 2, 3, 4: un golpe en cada tiempo.
// Eso es un compas de 4/4, y 128 de estos golpes por minuto son 128 BPM.
setcpm(128/4)
$: s("bd*4").bank("RolandTR909").gain(1.1)
