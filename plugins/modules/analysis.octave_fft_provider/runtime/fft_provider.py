"""Fixed four-bin Octave FFT provider for GX-TXT Compute Node."""
# SPDX-License-Identifier: GPL-3.0-only

import shutil


def run(context):
    """Run a four-bin FFT and publish the actual Octave values."""
    source = (
        "spectrum = fft([1, 0, -1, 0]); "
        "output = fopen('octave_fft.csv', 'w'); "
        "fprintf(output, 'bin,real,imaginary\\n'); "
        "fprintf(output, '%d,%.17g,%.17g\\n', "
        "[0:3; real(spectrum); imag(spectrum)]); "
        "fclose(output); "
        "printf('GNU Octave %s completed the four-bin FFT.\\n', version());"
    )
    context.run("octave", ["--no-init-file", "--no-site-file", "--quiet", "--eval", source])
    output = "octave_fft.csv"
    shutil.copyfile(context.scratch / output, context.output / output)
    columns = [
        {"id": name, "dtype": dtype, "unit": "1"}
        for name, dtype in (("bin", "int32"), ("real", "float64"), ("imaginary", "float64"))
    ]
    context.publish_output(output, "octave_fft", "csv", columns)
    context.summary({"validation": "fixed_octave_fft_completed", "rows": 4})
