from qrisp import QuantumVariable, measure, reset, x


def reset_array():
    """Resets all qubits of a variable at once."""
    qv = QuantumVariable(3)
    x(qv)
    reset(qv)
    x(qv[1])
    return measure(qv)
