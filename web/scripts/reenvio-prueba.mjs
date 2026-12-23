// (temporal) ¿Qué servidores que reenvían mensajes por WebSocket contestan, y cuánto demoran? Dos conexiones, 5 idas y vueltas.
const str = (s) => {
  const b = Buffer.from(s);
  return Buffer.concat([Buffer.from([b.length >> 8, b.length & 255]), b]);
};
const packet = (type, body) => {
  const size = [];
  let n = body.length;
  do {
    size.push((n % 128) | (n > 127 ? 128 : 0));
    n = Math.floor(n / 128);
  } while (n);
  return Buffer.concat([Buffer.from([type, ...size]), body]);
};
const topic = "anil-online-prueba/" + Math.random().toString(36).slice(2);
function open(url, listen, onData) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url, "mqtt");
    ws.binaryType = "arraybuffer";
    setTimeout(() => reject(new Error("sin respuesta en 12 s")), 12000);
    ws.onerror = (e) => reject(new Error(e.message || "no conecta"));
    ws.onopen = () => ws.send(packet(0x10, Buffer.concat([str("MQTT"), Buffer.from([4, 2, 0, 60]), str("anil" + Math.random().toString(36).slice(2, 12))])));
    ws.onmessage = ({ data }) => {
      const b = Buffer.from(data);
      if (b[0] >> 4 === 2) b[3] === 0 ? ws.send(packet(0x82, Buffer.concat([Buffer.from([0, 1]), str(listen), Buffer.from([0])]))) : reject(new Error("rechazado " + b[3]));
      else if (b[0] >> 4 === 9) resolve(ws);
      else if (b[0] >> 4 === 3) onData(b);
    };
  });
}
for (const url of ["wss://broker.emqx.io:8084/mqtt", "wss://broker.hivemq.com:8884/mqtt", "wss://test.mosquitto.org:8081/mqtt", "wss://mqtt.eclipseprojects.io:443/mqtt"]) {
  try {
    const start = performance.now();
    let back = null;
    const a = await open(url, topic + "/a", () => back?.());
    const b = await open(url, topic + "/b", () => b.send(packet(0x30, Buffer.concat([str(topic + "/a"), Buffer.from("x")]))));
    const ready = Math.round(performance.now() - start);
    const trips = [];
    for (let i = 0; i < 5; i++) {
      const t = performance.now();
      await new Promise((r, j) => {
        back = r;
        a.send(packet(0x30, Buffer.concat([str(topic + "/b"), Buffer.from("x")])));
        setTimeout(() => j(new Error("no volvió")), 8000);
      });
      trips.push(Math.round(performance.now() - t));
    }
    console.log(`✅ ${url}: listo en ${ready} ms · ida y vuelta ${trips.join("/")} ms`);
    a.close();
    b.close();
  } catch (e) {
    console.log(`❌ ${url}: ${e.message}`);
  }
}
process.exit(0);
