# Block Blast AI
Watch the demo!
https://youtu.be/EItGFnC_GEQ

Utilizes opencv image processing, uses recursion to find every single possible permutation, and uses numpy to compute the score for every permutation

High score: 1,974,176
# 🧩 Block Blast Copilot — Real-Time Board Detection & Optimal Move Solver

An intelligent desktop assistant that automatically captures the game screen, recognizes the $8 \times 8$ board state and incoming block pieces using **Computer Vision**, and computes optimal real-time move sequences using **Backtracking & Heuristic Search** with under **0.5 seconds** of latency.

---

## 🚀 Key Features

* **Real-Time Screen Capture & ROI Calibration**: Interactive screen region selection via a lightweight **Tkinter** overlay UI, allowing dynamic calibration for any emulator or screen resolution.
* **Computer Vision Board & Piece Extraction**:
  * **Grid Alignment**: Uses Grayscale conversion, Gaussian Blur, Canny Edge Detection, and **Hough Line Transform** to accurately detect and slice the $8 \times 8$ board grid.
  * **State & Piece Recognition**: Analyzes the **HSV color space** and pixel density within each cell and piece slot to distinguish empty cells, placed blocks, and the 3 available block shapes.
* **High-Speed Algorithmic Solver**:
  * **Exhaustive Backtracking + Greedy Pruning**: Evaluates all valid permutations ($3! = 6$ orders) and placement coordinates for the 3 available blocks.
  * **Multi-Factor Heuristic Evaluation**: Scores board states by maximizing row/column line clears, minimizing isolated single-cell holes, preserving large contiguous open regions, and maintaining combo streaks.
* **Visual Move Overlay & Top-3 Recommendations**: Displays step-by-step placement overlays, countdown timers, and the top 3 highest-scoring move sequences directly on the desktop interface.

---

## 🛠️ Tech Stack & Architecture

* **Language**: Python 3.9+
* **Computer Vision**: OpenCV (`cv2`), NumPy, Pillow / MSS (fast screen capture)
* **Algorithms**: Backtracking Search, Greedy Heuristics, Spatial Grid Analysis
* **GUI**: Tkinter

### Processing Pipeline

```text
[Screen Capture (MSS/PIL)] 
        │
        ▼
[OpenCV Preprocessing] ──► Grayscale ─► Gaussian Blur ─► Canny Edges ─► Hough Lines (8x8 Grid)
        │
        ▼
[HSV Color & Pixel Analysis] ──► Extract 8x8 Binary Matrix + 3 Piece Matrices
        │
        ▼
[Backtracking & Heuristic Solver] ──► Evaluate 3! Permutations ─► Score Line Clears & Holes
        │
        ▼
[Tkinter Overlay UI] ──► Render Top-3 Optimal Placements (< 0.5s total latency)
```

---

## 📦 Installation & Setup

### 1. Clone the repository
```bash
git clone https://github.com/VuongDuc6565/Block-Blast-Computer-Vision-Solver.git
cd Block-Blast-Computer-Vision-Solver
```

### 2. Create a virtual environment (Recommended)
```bash
python -m venv .venv

# Windows
.\.venv\Scripts\activate

# Linux / macOS
source .venv/bin/activate
```

### 3. Install dependencies
```bash
pip install opencv-python numpy pillow mss
```

---

## 🎮 Usage

1. Launch your mobile emulator (e.g., BlueStacks, LDPlayer) or screen-mirroring tool running **Block Blast**.
2. Run the Copilot application:
   ```bash
   python main.py
   ```
3. **Calibrate ROI**: Use the UI selector to draw bounding boxes over:
   * The main **$8 \times 8$ game board**.
   * The **bottom tray** containing the 3 incoming block pieces.
4. Click **Start / Auto-Solve** to view real-time move recommendations on the dashboard.

---

## 🧠 Heuristic Scoring Function

To ensure long-term survival and high combo scores rather than just immediate clears, the solver evaluates each resulting board state $S$ using a weighted linear combination:

$$\text{Score}(S) = w_1 \cdot \text{LinesCleared}(S) - w_2 \cdot \text{IsolatedHoles}(S) + w_3 \cdot \text{MaxOpenArea}(S) - w_4 \cdot \text{EdgeFragmentation}(S)$$

* **Lines Cleared**: Rewards clearing multiple rows/columns simultaneously and maintaining combo chains.
* **Isolated Holes**: Penalizes unreachable $1 \times 1$ or narrow gaps that block large $3 \times 3$ or $1 \times 5$ pieces.
* **Max Open Area**: Rewards keeping large contiguous open regions available for bulky pieces.

---

## 👥 Team & Contributions

* **Duong Duc Vuong** *(Team Lead)* — System architecture, OpenCV board/piece detection pipeline (Hough Lines, HSV thresholding), and Backtracking solver performance optimization (< 0.5s latency).
* **Team Members (3-person team)** — UI/UX design in Tkinter, heuristic weight tuning, and edge-case testing across varied block themes.

---

## 📄 License

This project is open-source and available under the [MIT License](LICENSE).
