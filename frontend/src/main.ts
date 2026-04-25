import "./style.css";
import Plotly from "plotly.js-dist-min";

type AlgorithmId = "ga" | "pso" | "sa";

type AlgorithmMeta = {
  id: AlgorithmId;
  name: string;
  description: string;
  defaults: Record<string, number>;
};

type MetaResponse = {
  function: {
    id: string;
    name: string;
    objective: "maximize";
    bounds: {
      min: number;
      max: number;
    };
    reference: {
      x: number;
      y: number;
      value: number;
    };
  };
  algorithms: AlgorithmMeta[];
};

type OptimizeResponse = {
  algorithm: AlgorithmId;
  functionId: string;
  objective: "maximize";
  bestPoint: {
    x: number;
    y: number;
  };
  bestValue: number;
  history: number[];
  iterations: number;
  requestedIterations: number;
  stoppedEarly: boolean;
  elapsedMs: number;
  paramsUsed: Record<string, number>;
  reference: {
    x: number;
    y: number;
    value: number;
  };
};

type ParameterDefinition = {
  key: string;
  label: string;
  hint: string;
  step: string;
};

const fallbackAlgorithmNames: Record<AlgorithmId, string> = {
  ga: "Генетический алгоритм",
  pso: "Метод роя частиц",
  sa: "Параллельная имитация отжига"
};

const parameterDefinitions: Record<AlgorithmId, ParameterDefinition[]> = {
  ga: [
    { key: "populationSize", label: "Размер популяции", hint: "Количество особей в поколении", step: "1" },
    { key: "generations", label: "Поколения", hint: "Число шагов эволюции", step: "1" },
    { key: "crossoverRate", label: "Вероятность скрещивания", hint: "Вероятность арифметического скрещивания", step: "0.01" },
    { key: "mutationRate", label: "Вероятность мутации", hint: "Вероятность гауссовой мутации", step: "0.01" },
    { key: "earlyStopPatience", label: "Окно ранней остановки", hint: "Сколько шагов ждать без значимого улучшения", step: "1" },
    { key: "minImprovement", label: "Минимальное улучшение", hint: "Минимальный прирост лучшего значения для сброса ожидания", step: "0.000001" }
  ],
  pso: [
    { key: "swarmSize", label: "Размер роя", hint: "Количество частиц", step: "1" },
    { key: "iterations", label: "Итерации", hint: "Число шагов оптимизации", step: "1" },
    { key: "inertia", label: "Инерция", hint: "Коэффициент сохранения скорости", step: "0.01" },
    { key: "cognitive", label: "Когнитивный коэффициент", hint: "Тяга к собственной лучшей точке", step: "0.01" },
    { key: "social", label: "Социальный коэффициент", hint: "Тяга к глобальной лучшей точке", step: "0.01" },
    { key: "earlyStopPatience", label: "Окно ранней остановки", hint: "Сколько шагов ждать без значимого улучшения", step: "1" },
    { key: "minImprovement", label: "Минимальное улучшение", hint: "Минимальный прирост лучшего значения для сброса ожидания", step: "0.000001" }
  ],
  sa: [
    { key: "chains", label: "Число цепочек", hint: "Количество независимых запусков отжига", step: "1" },
    { key: "iterations", label: "Итерации", hint: "Количество шагов охлаждения", step: "1" },
    { key: "initialTemp", label: "Начальная температура", hint: "Стартовое значение температурного режима", step: "0.1" },
    { key: "coolingRate", label: "Скорость охлаждения", hint: "Множитель уменьшения температуры на шаге", step: "0.001" },
    { key: "stepSigma", label: "Сигма шага", hint: "Размер случайного смещения точки", step: "0.1" },
    { key: "earlyStopPatience", label: "Окно ранней остановки", hint: "Сколько шагов ждать без значимого улучшения", step: "1" },
    { key: "minImprovement", label: "Минимальное улучшение", hint: "Минимальный прирост лучшего значения для сброса ожидания", step: "0.000001" }
  ]
};

const parameterNameMap: Record<string, string> = {
  populationSize: "Размер популяции",
  generations: "Поколения",
  crossoverRate: "Вероятность скрещивания",
  mutationRate: "Вероятность мутации",
  elitism: "Элитизм",
  tournamentSize: "Размер турнира",
  mutationSigma: "Сигма мутации",
  swarmSize: "Размер роя",
  iterations: "Итерации",
  inertia: "Инерция",
  cognitive: "Когнитивный коэффициент",
  social: "Социальный коэффициент",
  maxVelocity: "Максимальная скорость",
  chains: "Число цепочек",
  initialTemp: "Начальная температура",
  coolingRate: "Скорость охлаждения",
  stepSigma: "Сигма шага",
  earlyStopPatience: "Окно ранней остановки",
  minImprovement: "Минимальное улучшение",
  seed: "Зерно"
};

const algorithmNotes: Record<AlgorithmId, string> = {
  ga: "Вещественный генетический алгоритм с турнирным отбором, арифметическим скрещиванием, гауссовой мутацией и элитизмом",
  pso: "Непрерывный метод роя частиц с ограничением скоростей и общей глобальной лучшей точкой",
  sa: "Параллельная имитация отжига реализована как детерминированная многозапусковая аппроксимация с последовательным проходом по нескольким цепочкам"
};

const app = document.querySelector<HTMLDivElement>("#app");

if (!app) {
  throw new Error("Не найден корневой элемент приложения");
}

app.innerHTML = `
  <main class="page">
    <section class="hero">
      <p class="eyebrow">ТЕОРИЯ СИСТЕМ И СИСТЕМНЫЙ АНАЛИЗ</p>
      <div class="title-row">
        <h1>Оптимизация функции Schwefel</h1>
      </div>
    </section>

    <section class="panel controls-panel">
      <form id="optimizer-form" class="fields">
        <div class="form-heading">
          <h2 class="section-title">Параметры запуска</h2>
          <p class="section-copy">Выберите метод и настройте его ключевые коэффициенты</p>
        </div>

        <div class="fields-grid">
          <div class="field">
            <label for="algorithm">Метод оптимизации</label>
            <select id="algorithm" name="algorithm">
              <option value="ga">Генетический алгоритм</option>
              <option value="pso">Метод роя частиц</option>
              <option value="sa">Параллельная имитация отжига</option>
            </select>
            <span>Выберите алгоритм для текущего запуска</span>
          </div>

          <div class="field">
            <label for="seed">Зерно генератора</label>
            <input id="seed" name="seed" type="number" min="0" step="1" value="42" />
            <span>При одинаковом зерне результаты остаются детерминированными</span>
          </div>

          <div id="parameter-fields" class="parameter-fields"></div>
        </div>

        <p id="algorithm-note" class="algorithm-note"></p>

        <div class="actions">
          <button id="run-button" class="button" type="submit">Запустить оптимизацию</button>
        </div>
        <p id="status" class="status"></p>
      </form>
    </section>

    <section class="visuals">
      <article class="panel visual-card visual-card-surface">
        <header>
          <h2>Поверхность функции Schwefel</h2>
          <p>На графике отмечены теоретический оптимум и текущий найденный результат</p>
        </header>
        <div id="surface-plot" class="plot plot-surface"></div>
      </article>

      <section class="lower-grid">
        <article class="panel visual-card">
          <header>
            <h2>Сходимость алгоритма</h2>
            <p>График лучшего найденного значения по итерациям или поколениям</p>
          </header>
          <div id="history-plot" class="plot plot-history"></div>
        </article>

        <article class="panel visual-card">
          <header>
            <h2>Результат оптимизации</h2>
            <p>Лучшая точка, найденная серверной частью на Julia, и фактически использованные параметры</p>
          </header>
          <div id="result-grid" class="result-grid"></div>
        </article>
      </section>
    </section>
  </main>
`;

const form = document.querySelector<HTMLFormElement>("#optimizer-form");
const algorithmSelect = document.querySelector<HTMLSelectElement>("#algorithm");
const parameterFields = document.querySelector<HTMLDivElement>("#parameter-fields");
const statusNode = document.querySelector<HTMLParagraphElement>("#status");
const algorithmNote = document.querySelector<HTMLParagraphElement>("#algorithm-note");
const resultGrid = document.querySelector<HTMLDivElement>("#result-grid");
const runButton = document.querySelector<HTMLButtonElement>("#run-button");
const surfacePlot = document.querySelector<HTMLDivElement>("#surface-plot");
const historyPlot = document.querySelector<HTMLDivElement>("#history-plot");

if (!form || !algorithmSelect || !parameterFields || !statusNode || !algorithmNote || !resultGrid || !runButton || !surfacePlot || !historyPlot) {
  throw new Error("Не удалось найти обязательные элементы интерфейса");
}

const formNode: HTMLFormElement = form;
const algorithmSelectNode: HTMLSelectElement = algorithmSelect;
const parameterFieldsNode: HTMLDivElement = parameterFields;
const statusNodeRef: HTMLParagraphElement = statusNode;
const algorithmNoteNode: HTMLParagraphElement = algorithmNote;
const resultGridNode: HTMLDivElement = resultGrid;
const runButtonNode: HTMLButtonElement = runButton;
const surfacePlotNode: HTMLDivElement = surfacePlot;
const historyPlotNode: HTMLDivElement = historyPlot;

let meta: MetaResponse | null = null;
let algorithmMap: Record<AlgorithmId, AlgorithmMeta> | null = null;
let lastResult: OptimizeResponse | null = null;

const surfaceGrid = createSurfaceGrid();

function schwefel(x: number, y: number): number {
  return x * Math.sin(Math.sqrt(Math.abs(x))) + y * Math.sin(Math.sqrt(Math.abs(y)));
}

function formatNumber(value: number, digits = 4): string {
  return Number.isFinite(value) ? value.toFixed(digits) : "—";
}

function getAlgorithmName(algorithm: AlgorithmId): string {
  return algorithmMap?.[algorithm]?.name ?? fallbackAlgorithmNames[algorithm];
}

function getParameterDisplayName(key: string): string {
  return parameterNameMap[key] ?? key;
}

function formatParamsUsed(params: Record<string, number>): string {
  return Object.entries(params)
    .map(([key, value]) => `${getParameterDisplayName(key)} = ${value}`)
    .join(", ");
}

function createSurfaceGrid(points = 45) {
  const min = -500;
  const max = 500;
  const x: number[] = [];
  const y: number[] = [];
  const z: number[][] = [];

  for (let row = 0; row < points; row += 1) {
    const yValue = min + ((max - min) * row) / (points - 1);
    y.push(yValue);
  }

  for (let col = 0; col < points; col += 1) {
    const xValue = min + ((max - min) * col) / (points - 1);
    x.push(xValue);
  }

  for (const yValue of y) {
    const row: number[] = [];
    for (const xValue of x) {
      row.push(schwefel(xValue, yValue));
    }
    z.push(row);
  }

  return { x, y, z };
}

function setStatus(message: string, tone: "neutral" | "error" | "success" = "neutral"): void {
  statusNodeRef.textContent = message;
  statusNodeRef.className = `status${tone === "neutral" ? "" : ` ${tone}`}`;
}

function setRunning(running: boolean): void {
  const controls = formNode.querySelectorAll<HTMLInputElement | HTMLSelectElement | HTMLButtonElement>("input, select, button");
  controls.forEach((control) => {
    control.disabled = running;
  });
  runButtonNode.textContent = running ? "Выполняется" : "Запустить оптимизацию";
}

function renderAlgorithmOptions(): void {
  algorithmSelectNode.innerHTML = (["ga", "pso", "sa"] as AlgorithmId[])
    .map((algorithm) => `<option value="${algorithm}">${getAlgorithmName(algorithm)}</option>`)
    .join("");
}

function renderParameterFields(algorithm: AlgorithmId): void {
  if (!algorithmMap) {
    return;
  }

  const defs = parameterDefinitions[algorithm];
  const defaults = algorithmMap[algorithm].defaults;

  parameterFieldsNode.innerHTML = defs
    .map(
      (definition) => `
        <div class="field">
          <label for="${definition.key}">${definition.label}</label>
          <input id="${definition.key}" name="${definition.key}" type="number" value="${defaults[definition.key]}" step="${definition.step}" />
          <span>${definition.hint}</span>
        </div>
      `
    )
    .join("");

  algorithmNoteNode.textContent = algorithmNotes[algorithm];
}

function renderResult(result: OptimizeResponse | null): void {
  if (!result) {
    resultGridNode.innerHTML = `
      <div class="metric"><small>Метод</small><strong>Запуск не выполнен</strong></div>
      <div class="metric"><small>Лучший x</small><strong>—</strong></div>
      <div class="metric"><small>Лучший y</small><strong>—</strong></div>
      <div class="metric"><small>Лучшее значение</small><strong>—</strong></div>
      <div class="metric"><small>Время</small><strong>—</strong></div>
    `;
    return;
  }

  resultGridNode.innerHTML = `
    <div class="metric"><small>Метод</small><strong>${getAlgorithmName(result.algorithm)}</strong></div>
    <div class="metric"><small>Лучший x</small><strong>${formatNumber(result.bestPoint.x)}</strong></div>
    <div class="metric"><small>Лучший y</small><strong>${formatNumber(result.bestPoint.y)}</strong></div>
    <div class="metric"><small>Лучшее значение</small><strong>${formatNumber(result.bestValue)}</strong></div>
    <div class="metric"><small>Время выполнения</small><strong>${result.elapsedMs} мс</strong></div>
    <div class="metric"><small>Итерации</small><strong>${result.iterations} из ${result.requestedIterations}</strong></div>
    <div class="metric"><small>Остановка</small><strong>${result.stoppedEarly ? "Ранняя остановка" : "Достигнут лимит"}</strong></div>
    <div class="metric"><small>Теоретическое значение</small><strong>${formatNumber(result.reference.value)}</strong></div>
    <div class="metric"><small>Теоретический x</small><strong>${formatNumber(result.reference.x)}</strong></div>
    <div class="metric"><small>Теоретический y</small><strong>${formatNumber(result.reference.y)}</strong></div>
    <div class="metric metric-wide"><small>Фактические параметры</small><strong>${formatParamsUsed(result.paramsUsed)}</strong></div>
  `;
}

async function renderSurface(result: OptimizeResponse | null): Promise<void> {
  if (!meta) {
    return;
  }

  const reference = meta.function.reference;
  const traces: unknown[] = [
    {
      type: "surface",
      x: surfaceGrid.x,
      y: surfaceGrid.y,
      z: surfaceGrid.z,
      colorscale: "Greys",
      opacity: 0.94,
      showscale: true,
      contours: {
        z: {
          show: true,
          usecolormap: false,
          highlightwidth: 1,
          color: "rgba(0, 0, 0, 0.2)"
        }
      }
    },
    {
      type: "scatter3d",
      mode: "markers",
      name: "Теоретический оптимум",
      x: [reference.x],
      y: [reference.y],
      z: [reference.value],
      marker: {
        size: 6,
        color: "#000000"
      }
    }
  ];

  if (result) {
    traces.push({
      type: "scatter3d",
      mode: "markers",
      name: "Найденная точка",
      x: [result.bestPoint.x],
      y: [result.bestPoint.y],
      z: [result.bestValue],
      marker: {
        size: 7,
        color: "#4b4b4b"
      }
    });
  }

  await Plotly.newPlot(
    surfacePlotNode,
    traces,
    {
      margin: { t: 0, r: 0, b: 0, l: 0 },
      paper_bgcolor: "#ffffff",
      plot_bgcolor: "#ffffff",
      scene: {
        aspectmode: "manual",
        aspectratio: { x: 1.28, y: 1.28, z: 1.08 },
        domain: {
          x: [0.0, 0.92],
          y: [0.06, 1.0]
        },
        xaxis: { title: "x", backgroundcolor: "#ffffff", gridcolor: "rgba(0,0,0,0.08)", zerolinecolor: "rgba(0,0,0,0.15)" },
        yaxis: { title: "y", backgroundcolor: "#ffffff", gridcolor: "rgba(0,0,0,0.08)", zerolinecolor: "rgba(0,0,0,0.15)" },
        zaxis: { title: "f(x, y)", backgroundcolor: "#ffffff", gridcolor: "rgba(0,0,0,0.08)", zerolinecolor: "rgba(0,0,0,0.15)" },
        camera: { eye: { x: 1.72, y: -1.88, z: 1.04 } }
      },
      legend: {
        orientation: "h",
        x: 0.02,
        xanchor: "left",
        y: 0.02,
        yanchor: "bottom",
        bgcolor: "rgba(255, 255, 255, 0.78)"
      }
    },
    {
      responsive: true,
      displaylogo: false
    }
  );
}

async function renderHistory(history: number[]): Promise<void> {
  const trace =
    history.length > 0
      ? [
          {
            type: "scatter",
            mode: "lines",
            x: history.map((_, index) => index + 1),
            y: history,
            line: {
              color: "#000000",
              width: 3
            },
            fill: "tozeroy",
            fillcolor: "rgba(0, 0, 0, 0.08)"
          }
        ]
      : [
          {
            type: "scatter",
            mode: "lines",
            x: [],
            y: []
          }
        ];

  await Plotly.newPlot(
    historyPlotNode,
    trace,
    {
      margin: { t: 16, r: 16, b: 42, l: 56 },
      paper_bgcolor: "#ffffff",
      plot_bgcolor: "#ffffff",
      xaxis: { title: "Итерация" },
      yaxis: { title: "Лучшее значение" },
      annotations:
        history.length === 0
          ? [
              {
                text: "Запустите алгоритм, чтобы увидеть график сходимости",
                showarrow: false,
                x: 0.5,
                y: 0.5,
                xref: "paper",
                yref: "paper",
                font: {
                  color: "#000000",
                  size: 15
                }
              }
            ]
          : []
    },
    {
      responsive: true,
      displaylogo: false
    }
  );
}

async function fetchMeta(): Promise<MetaResponse> {
  const response = await fetch("/api/meta");
  if (!response.ok) {
    throw new Error("Не удалось загрузить метаданные API");
  }
  return (await response.json()) as MetaResponse;
}

function collectParams(algorithm: AlgorithmId): Record<string, number> {
  const definitions = parameterDefinitions[algorithm];
  return definitions.reduce<Record<string, number>>((accumulator, definition) => {
    const input = document.querySelector<HTMLInputElement>(`#${definition.key}`);
    if (!input) {
      throw new Error(`Не найдено поле «${definition.label}»`);
    }

    const value = Number(input.value);
    if (!Number.isFinite(value)) {
      throw new Error(`Некорректное числовое значение для поля «${definition.label}»`);
    }

    accumulator[definition.key] = value;
    return accumulator;
  }, {});
}

async function runOptimization(event: SubmitEvent): Promise<void> {
  event.preventDefault();
  const algorithm = algorithmSelectNode.value as AlgorithmId;

  try {
    setRunning(true);
    setStatus("Выполняется оптимизация", "neutral");

    const seedInput = document.querySelector<HTMLInputElement>("#seed");
    if (!seedInput) {
      throw new Error("Не найдено поле «Зерно генератора»");
    }

    const payload = {
      algorithm,
      seed: Number(seedInput.value),
      params: collectParams(algorithm)
    };

    const response = await fetch("/api/optimize", {
      method: "POST",
      headers: {
        "Content-Type": "application/json"
      },
      body: JSON.stringify(payload)
    });

    const data = (await response.json()) as OptimizeResponse | { error: string };

    if (!response.ok) {
      throw new Error("error" in data ? data.error : "Не удалось выполнить оптимизацию");
    }

    lastResult = data as OptimizeResponse;
    renderResult(lastResult);
    await Promise.all([renderSurface(lastResult), renderHistory(lastResult.history)]);
    setStatus(`Оптимизация завершена: ${getAlgorithmName(lastResult.algorithm)} за ${lastResult.elapsedMs} мс`, "success");
  } catch (error) {
    const message = error instanceof Error ? error.message : "Произошла непредвиденная ошибка";
    setStatus(message, "error");
  } finally {
    setRunning(false);
  }
}

async function initialize(): Promise<void> {
  try {
    setStatus("Загрузка метаданных серверного API", "neutral");
    meta = await fetchMeta();
    algorithmMap = meta.algorithms.reduce<Record<AlgorithmId, AlgorithmMeta>>((accumulator, algorithm) => {
      accumulator[algorithm.id] = algorithm;
      return accumulator;
    }, {} as Record<AlgorithmId, AlgorithmMeta>);

    renderAlgorithmOptions();
    renderParameterFields("ga");
    renderResult(null);
    await Promise.all([renderSurface(null), renderHistory([])]);
    setStatus("Приложение готово, выберите метод и запустите оптимизацию", "neutral");
  } catch (error) {
    const message = error instanceof Error ? error.message : "Не удалось инициализировать приложение";
    setStatus(message, "error");
  }
}

algorithmSelectNode.addEventListener("change", () => {
  renderParameterFields(algorithmSelectNode.value as AlgorithmId);
});

formNode.addEventListener("submit", (event) => {
  void runOptimization(event);
});

window.addEventListener("resize", () => {
  void Plotly.Plots.resize(surfacePlotNode);
  void Plotly.Plots.resize(historyPlotNode);
});

void initialize();
