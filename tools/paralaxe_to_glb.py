"""Run inside Blender 4.x; convert trusted local ODM OBJ into a centered GLB."""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--dataset', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--meters-per-unit', required=True, type=float)
    parser.add_argument('--up', required=True, choices=['Y', 'Z'])
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:])
    if not math.isfinite(args.meters_per_unit) or args.meters_per_unit <= 0:
        parser.error('meters-per-unit must be positive and finite')
    src = args.dataset.resolve() / 'odm_texturing/odm_textured_model.obj'
    dst = args.output.resolve()
    manifest = dst.with_suffix('.json')
    if not src.is_file() or dst.suffix.lower() != '.glb':
        parser.error('ODM OBJ missing or output is not GLB')
    if dst.exists() or manifest.exists():
        parser.error('output or manifest exists; choose a new path')
    if dst.is_relative_to(args.dataset.resolve()):
        parser.error('output must remain outside the original dataset')
    dst.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.wm.obj_import(filepath=str(src), up_axis=args.up,
                                   forward_axis='Y' if args.up == 'Z' else 'NEGATIVE_Z',
                                   global_scale=args.meters_per_unit)
    if 'FINISHED' not in result:
        raise RuntimeError('OBJ import failed')
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
    if not meshes:
        raise RuntimeError('No mesh objects imported')
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(c) for obj in meshes for c in obj.bound_box]
    low = Vector(tuple(min(v[i] for v in corners) for i in range(3)))
    high = Vector(tuple(max(v[i] for v in corners) for i in range(3)))
    origin = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
    for obj in meshes:
        transform = obj.matrix_world.copy()
        transform.translation -= origin
        obj.matrix_world = transform
    bpy.context.view_layer.update()
    result = bpy.ops.export_scene.gltf(filepath=str(dst), export_format='GLB',
                                       export_yup=True, export_animations=False)
    if 'FINISHED' not in result or not dst.is_file():
        raise RuntimeError('GLB export failed')
    hasher = hashlib.sha256()
    with src.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            hasher.update(chunk)
    digest = hasher.hexdigest()
    manifest.write_text(json.dumps({
        'schema': 'sis.flight.scene/0.1', 'source_obj': str(src),
        'source_obj_sha256': digest, 'glb': dst.name,
        'meters_per_unit_user_declared': args.meters_per_unit, 'obj_up': args.up,
        'blender_origin_m': list(origin), 'bounds_m': list(high - low),
        'georeferenced': False, 'collision_validated': False,
        'source_textures_hash_verified': False,
    }, indent=2) + '\n', encoding='utf-8')
    print('FLIGHT_SCENE_EXPORTED', dst)


if __name__ == '__main__':
    main()
