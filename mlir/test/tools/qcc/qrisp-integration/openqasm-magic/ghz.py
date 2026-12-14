from qrisp import QuantumVariable, h, cx

def ghz():
    """A GHZ state on 3 qubits."""
    n = 3
    qv = QuantumVariable(n)

    h(qv[0])
    for i in range(1, n):
        cx(qv[i - 1], qv[i])

    return qv
