# SignBridge landmark samples

The four NumPy files were extracted with Google MediaPipe Holistic from seconds 1–4 of the matching [local ZSL review clips](../continuous-zsl/review-clips/README.md). Each file is finite float32 data shaped `[30, 554]`. Add a batch dimension for an ONNX input shaped `[1, 30, 554]`. These are unlabeled pipeline fixtures. Use the original clip notes to review sign boundaries and meaning.

The external `dgs-example.pose` file is a German Sign Language sample in Pose Format. It is available for testing Pose Format readers and needs conversion before it can enter the SignBridge pipeline. Review the corpus terms for downstream use.

- [Published DGS sample and example code](https://github.com/sign-language-processing/segmentation)
- [DGS Corpus usage terms](https://www.sign-lang.uni-hamburg.de/meinedgs/ling/license_en.html)
- [Original ZSL video sources](../continuous-zsl/sources.json)
