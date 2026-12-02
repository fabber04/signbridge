const packageUrl = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@1.2.3';
const modelUrl = 'https://huggingface.co/litert-community/MediaPipe-HolisticLandmarker/resolve/main/holistic_landmarker.task';
const camera = document.querySelector('#camera');
const canvas = document.querySelector('#landmarks');
const stage = document.querySelector('#stage');
const placeholder = document.querySelector('#placeholder');
const status = document.querySelector('#status');
const startButton = document.querySelector('#start');
const stopButton = document.querySelector('#stop');
const clipInput = document.querySelector('#clip');
const context = canvas.getContext('2d');

let trackerPromise;
let stream;
let clipUrl;
let animationFrame;
let captureRequest = 0;

async function initializeTracker() {
  const { FilesetResolver, HolisticLandmarker, DrawingUtils } = await import(packageUrl + '/+esm');
  const files = await FilesetResolver.forVisionTasks(packageUrl + '/wasm');
  const tracker = await HolisticLandmarker.createFromOptions(files, {
    baseOptions: { modelAssetPath: modelUrl },
    runningMode: 'VIDEO',
    minFaceSuppressionThreshold: 0.5,
    minPoseSuppressionThreshold: 0.5,
  });
  return { tracker, HolisticLandmarker, drawing: new DrawingUtils(context) };
}

function stopTracking(message = 'Tracking stopped.') {
  captureRequest++;
  cancelAnimationFrame(animationFrame);
  for (const track of stream?.getTracks() ?? []) track.stop();
  stream = undefined;
  camera.pause();
  camera.srcObject = null;
  camera.removeAttribute('src');
  if (clipUrl) {
    camera.load();
    URL.revokeObjectURL(clipUrl);
    clipUrl = undefined;
  }
  camera.hidden = canvas.hidden = true;
  placeholder.hidden = false;
  startButton.disabled = false;
  clipInput.disabled = false;
  stopButton.disabled = true;
  status.textContent = message;
}

function trackFrames({ tracker, HolisticLandmarker, drawing }, isClip) {
  let lastTime = -1;
  function frame() {
    try {
      if (camera.readyState >= 2 && camera.currentTime !== lastTime) {
        lastTime = camera.currentTime;
        const result = tracker.detectForVideo(camera, performance.now());
        const pose = firstLandmarkSet(result.poseLandmarks);
        const left = firstLandmarkSet(result.leftHandLandmarks);
        const right = firstLandmarkSet(result.rightHandLandmarks);
        context.clearRect(0, 0, canvas.width, canvas.height);
        const groups = [
          [pose, HolisticLandmarker.POSE_CONNECTIONS, '#63d6ff'],
          [left, HolisticLandmarker.HAND_CONNECTIONS, '#83ffd0'],
          [right, HolisticLandmarker.HAND_CONNECTIONS, '#ffd677'],
        ];
        for (const [points, connections, color] of groups) {
          if (!points?.length) continue;
          drawing.drawConnectors(points, connections, { color, lineWidth: 2 });
          drawing.drawLandmarks(points, { color, radius: 2.5 });
        }
        const hands = Number(left.length === 21) + Number(right.length === 21);
        const message = pose.length === 33 && hands
          ? `Pose and ${hands} ${hands === 1 ? 'hand' : 'hands'} tracked.`
          : isClip ? 'Pose and hands are not both visible in this frame.'
            : 'Keep your shoulders and at least one hand in view.';
        if (status.textContent !== message) status.textContent = message;
      }
      animationFrame = requestAnimationFrame(frame);
    } catch (error) {
      stopTracking(`Tracking stopped. ${error.message}`);
    }
  }
  animationFrame = requestAnimationFrame(frame);
}

function firstLandmarkSet(points = []) {
  return Array.isArray(points[0]) ? points[0] : points;
}

async function startTracking(clip) {
  const request = ++captureRequest;
  startButton.disabled = true;
  clipInput.disabled = true;
  stopButton.disabled = false;
  status.textContent = 'Loading MediaPipe…';
  try {
    trackerPromise ??= initializeTracker().catch(error => {
      trackerPromise = undefined;
      throw error;
    });
    const tracking = await trackerPromise;
    if (request !== captureRequest) return;
    stage.classList.toggle('mirrored', !clip);
    if (clip) {
      status.textContent = 'Opening local video…';
      clipUrl = URL.createObjectURL(clip);
      camera.src = clipUrl;
    } else {
      status.textContent = 'Waiting for camera permission…';
      const capture = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user' }, audio: false });
      if (request !== captureRequest) {
        for (const track of capture.getTracks()) track.stop();
        return;
      }
      stream = capture;
      camera.srcObject = stream;
    }
    await camera.play();
    if (request !== captureRequest) return;
    canvas.width = camera.videoWidth;
    canvas.height = camera.videoHeight;
    stage.style.aspectRatio = `${canvas.width} / ${canvas.height}`;
    camera.hidden = canvas.hidden = false;
    placeholder.hidden = true;
    trackFrames(tracking, Boolean(clip));
  } catch (error) {
    if (request === captureRequest) {
      const message = error.name === 'NotAllowedError' && !clip
        ? 'Camera access was denied.'
        : error.name === 'NotSupportedError' && clip
          ? 'This browser cannot play the video encoding. Try the WebM copy.'
          : `Could not start tracking. ${error.message}`;
      stopTracking(message);
    }
  }
}

startButton.addEventListener('click', () => startTracking());
clipInput.addEventListener('change', () => {
  const clip = clipInput.files[0];
  clipInput.value = '';
  if (clip) startTracking(clip);
});
camera.addEventListener('ended', () => stopTracking('Video review finished.'));

stopButton.addEventListener('click', () => stopTracking());
window.addEventListener('pagehide', () => stopTracking());
