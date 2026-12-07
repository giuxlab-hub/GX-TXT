"""Create the original producer's bounded report for disposable 50k curves."""
import hashlib, json, math, sys
from pathlib import Path
from PIL import Image
framework, png, output = map(Path, sys.argv[1:4])
curves=int(sys.argv[4])
sys.path.insert(0, str(framework/'plugins/modules/viewer.curve_digitizer/python'))
from digitizer_model import Project, Series, DigitizedPoint, AxisConfig
from quality_diagnostics import inspect
project=Project(x_axis=AxisConfig(name='X',unit='s',minimum=0,maximum=9.99), y_axis=AxisConfig(name='Y',unit='V',minimum=2,maximum=13.98))
project.auto_calibrate_full_image(1000,600,y_down=True)
project.series=[Series(id=f'curve{c}',name=f'Curve {c}',points=[DigitizedPoint(id=f'point{c}_{i}',pixel_x=i%1000,pixel_y=200+100*math.sin(i*.01)+c*10,calibrated_x=(i%1000)*.01,calibrated_y=2+(200+100*math.sin(i*.01)+c*10)*.02) for i in range(50000//curves)]) for c in range(curves)]
measurement=dict(id='calibration0',label='Linear calibration',state='complete',calibration=project.calibration.to_dict(),axes=dict(x=project.x_axis.to_dict(),y=project.y_axis.to_dict()))
report=inspect({'source':{'dataset_id':'SOURCE_IMAGE','sha256':hashlib.sha256(png.read_bytes()).hexdigest()}},project,(1000,600),measurements=[measurement],published_row_count=50000,publication_layout='combined',raster_image=Image.open(png))
output.write_text(json.dumps(report,separators=(',',':')),encoding='utf-8')
