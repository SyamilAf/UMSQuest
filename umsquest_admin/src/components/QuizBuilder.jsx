let nextId = 0;
export const newQuestion = () => ({
  id: `q_${Date.now().toString(36)}_${++nextId}`,
  question: '',
  options: ['', '', '', ''],
  correctIndex: 0,
  explanation: '',
});

const LETTERS = 'ABCDEF';
const MAX_QUESTIONS = 20;

/**
 * Multiple-choice questions for a Quiz quest. Each question has 2–6 answers
 * and one correct answer (picked with the radio button).
 */
export default function QuizBuilder({ questions, onChange, errors = {} }) {
  const update = (i, patch) => onChange(questions.map((q, j) => (j === i ? { ...q, ...patch } : q)));
  const move = (from, to) => {
    if (to < 0 || to >= questions.length) return;
    const next = [...questions];
    const [m] = next.splice(from, 1);
    next.splice(to, 0, m);
    onChange(next);
  };

  return (
    <div className="quiz-builder">
      {questions.map((q, i) => (
        <div key={q.id} className={`quiz-q ${errors[i] ? 'has-error' : ''}`}>
          <div className="quiz-q-head">
            <span className="quiz-q-num">Q{i + 1}</span>
            <span className="cp-actions">
              <button type="button" aria-label="Move up" onClick={() => move(i, i - 1)} disabled={i === 0}>
                ↑
              </button>
              <button type="button" aria-label="Move down" onClick={() => move(i, i + 1)} disabled={i === questions.length - 1}>
                ↓
              </button>
              <button type="button" aria-label="Remove question" className="danger" onClick={() => onChange(questions.filter((_, j) => j !== i))}>
                ✕
              </button>
            </span>
          </div>
          <textarea
            rows={2}
            value={q.question}
            maxLength={240}
            onChange={(e) => update(i, { question: e.target.value })}
            placeholder="Question, e.g. In which year was the UMS Mosque completed?"
          />
          <div className="quiz-options">
            {q.options.map((opt, oi) => (
              <label key={oi} className={`quiz-option ${q.correctIndex === oi ? 'correct' : ''}`}>
                <input
                  type="radio"
                  name={`correct-${q.id}`}
                  checked={q.correctIndex === oi}
                  onChange={() => update(i, { correctIndex: oi })}
                  aria-label={`Answer ${LETTERS[oi]} is correct`}
                />
                <span className="quiz-letter">{LETTERS[oi]}</span>
                <input
                  value={opt}
                  maxLength={120}
                  onChange={(e) => update(i, { options: q.options.map((o, k) => (k === oi ? e.target.value : o)) })}
                  placeholder={`Answer ${LETTERS[oi]}`}
                />
                {q.options.length > 2 && (
                  <button
                    type="button"
                    aria-label={`Remove answer ${LETTERS[oi]}`}
                    onClick={() =>
                      update(i, {
                        options: q.options.filter((_, k) => k !== oi),
                        correctIndex: q.correctIndex === oi ? 0 : q.correctIndex > oi ? q.correctIndex - 1 : q.correctIndex,
                      })
                    }
                  >
                    ✕
                  </button>
                )}
              </label>
            ))}
          </div>
          <div className="quiz-q-foot">
            {q.options.length < 6 && (
              <button type="button" className="link-btn" onClick={() => update(i, { options: [...q.options, ''] })}>
                ＋ Add answer
              </button>
            )}
            <span className="quiz-hint">Select the correct answer with the circle.</span>
          </div>
          <input
            className="quiz-explain"
            value={q.explanation}
            maxLength={200}
            onChange={(e) => update(i, { explanation: e.target.value })}
            placeholder="Explanation shown after answering (optional)"
          />
          {errors[i] && <small className="field-error">{errors[i]}</small>}
        </div>
      ))}
      {questions.length < MAX_QUESTIONS && (
        <button type="button" className="btn btn-ghost add-row" onClick={() => onChange([...questions, newQuestion()])}>
          ＋ Add question
        </button>
      )}
    </div>
  );
}
