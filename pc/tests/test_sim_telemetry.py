from sim_telemetry import SimTelemetry


def test_shift_threshold_and_missing_simulator(monkeypatch):
    reader = SimTelemetry()
    for reading, reply in [
        ((3, 7499, 7500), b"RT\x04\x00"),
        ((3, 7500, 7500), b"RT\x04\x01"),
        ((-1, 1200, 0), b"RT\x00\x00"),
        (None, b"RT\xff\x00"),
    ]:
        monkeypatch.setattr(reader, "sample", lambda: reading)
        assert reader.reply() == reply


def test_extended_reply_includes_rpm_and_shift_point(monkeypatch):
    reader = SimTelemetry()
    monkeypatch.setattr(reader, "sample", lambda: (4, 7000.5, 7500))
    assert reader.reply(extended=True) == b"RT\x05\x00\x58\x1b\x4c\x1d"
    monkeypatch.setattr(reader, "sample", lambda: None)
    assert reader.reply(extended=True) == b"RT\xff\x00" + bytes(4)
