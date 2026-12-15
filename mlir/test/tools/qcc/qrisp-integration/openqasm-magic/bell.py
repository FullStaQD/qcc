from qrisp import QuantumVariable, h, cx

def bell():
    """A Bell pair."""
    qv = QuantumVariable(2)

    h(qv[0])
    cx(qv[0], qv[1])

    return qv
