// Reads the text and the QR code of a picture, in the browser. The picture goes nowhere: what is needed for it lies
// next to the app, and is fetched the first time. See tool/ocr.sh.
(() => {
  const loaded = {};
  const load = (src) => loaded[src] ??= new Promise((done, failed) => {
    const s = document.createElement('script');
    s.src = src;
    s.onload = done;
    s.onerror = () => { delete loaded[src]; s.remove(); failed(new Error('not there: ' + src)); };
    document.head.append(s);
  });

  const choose = (camera) => new Promise((done) => {
    const i = document.createElement('input');
    i.type = 'file';
    i.accept = 'image/*';
    if (camera) i.capture = 'environment';
    i.style.display = 'none';
    const end = (f) => { i.remove(); done(f); };
    i.addEventListener('change', () => end(i.files[0] ?? null));
    i.addEventListener('cancel', () => end(null));
    document.body.append(i);
    i.click();
  });

  const draw = async (file) => {
    const b = await createImageBitmap(file, { imageOrientation: 'from-image' });
    const most = Math.max(b.width, b.height);
    // Small letters are read better when they are larger, and a photo needs less than it has.
    const by = most > 2200 ? 2200 / most : most < 1100 ? 2 : 1;
    const c = document.createElement('canvas');
    c.width = Math.round(b.width * by);
    c.height = Math.round(b.height * by);
    const g = c.getContext('2d', { willReadFrequently: true });
    g.fillStyle = '#fff';
    g.fillRect(0, 0, c.width, c.height);
    g.drawImage(b, 0, 0, c.width, c.height);
    b.close();
    return c;
  };

  window.lemadRead = async (camera) => {
    const file = await choose(camera);
    if (!file) return null;
    const canvas = await draw(file);
    await Promise.all([load('ocr/tesseract.min.js'), load('ocr/jsQR.js')]);
    const at = new URL('ocr/', document.baseURI).href;
    const { data, width, height } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height);
    const code = jsQR(data, width, height)?.data;
    const worker = await Tesseract.createWorker('eng', 1, {
      workerPath: at + 'worker.min.js',
      corePath: at + 'core.js',
      langPath: at.slice(0, -1),
      workerBlobURL: false,
      cacheMethod: 'none',
    });
    try {
      const r = await worker.recognize(canvas);
      return { text: r.data.text, codes: code ? [code] : [] };
    } finally {
      await worker.terminate();
    }
  };
})();
