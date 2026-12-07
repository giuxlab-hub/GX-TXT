"""Project two already-admitted Function reads into an ordered C02 reference graph."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
from hashlib import sha256
import json

from definition_graph_v1 import DefinitionGraph
from pointwise_quantity_domains_v1 import pointwise_support

REFERENCE = 'gxtxt.math.source.function_reference.v1'
ADD = 'gxtxt.math.arithmetic.add.v1'


def _json(value):
    return json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(',',':')).encode()


def _operand(codec, wire, receipt):
    """Cross-check captured carrier and Dataset identity within an owner-held read."""
    digest = sha256(wire).hexdigest()
    if (receipt['schema'] != 'gxtxt.function-object.host-admission.v1'
            or receipt['mathematical_dataset_admission'] is not True
            or receipt['original_host_source_runtime_unit_checked'] is not True
            or digest != receipt['carrier_sha256'] or len(wire) != receipt['carrier_byte_count']):
        raise ValueError('The operand must identify the complete admitted canonical Function bytes.')
    tcl = codec._tcl
    decoded = tcl.call('::GX::workspaceNative','mathematical_carrier_decode',wire)
    source = codec.decode(str(decoded).encode())
    if source['provider']['provider_id'] != receipt['provider_id']:
        raise ValueError('The operand is associated with another Function provider.')
    projection = tcl.call('::GX::MathematicalSource::project',_json(source),receipt['object_schema_id'])
    for key in ('source_definition_sha256','source_metadata_sha256','source_view_sha256','source_projection_id'):
        if str(tcl.call('dict','get',projection,key)) != receipt[key]:
            raise ValueError('The captured Function differs from its original source projection.')
    dataset_id = receipt['dataset_id']
    revision = tcl.call('::GX::_datasetRevisionPortableFromToken',receipt['dataset_revision'])
    if not tcl.getboolean(tcl.call('::GX::_datasetRevisionPortableIdentifies',revision,dataset_id,digest)):
        raise ValueError('The Dataset revision does not identify the admitted operand bytes.')
    ref = dict(kind='canonical_dataset',id=dataset_id,content_sha256=digest,
               revision=str(tcl.call('format','%s',revision)))
    return source,ref


def project_addition(codec, catalog, operators, operands):
    """Produce native operator nodes and common support for the selected pair.

    The public caller owns the live Dataset captures and must recheck both
    revisions on delivery and publication. Projecting a graph grants neither.
    """
    if len(operands)!=2:
        raise ValueError('Pointwise addition requires two ordered operands.')
    rows = [_operand(codec,wire,receipt) for wire,receipt in operands]
    return _project(catalog, operators, rows, [receipt for _, receipt in operands])


def _project(catalog, operators, rows, receipts):
    sources = [source for source,_ in rows]
    if {source['provider']['provider_id'] for source in sources} != {
            'function.accepted_polynomial_v1','function.quantity_real_ast_v1'}:
        raise ValueError('Select an accepted polynomial and a declared physical Function.')
    domains = pointwise_support(*sources,'u')
    nodes = []
    for identity,(source,ref),receipt in zip(('left','right'),rows,receipts):
        nodes.append(dict(id=identity,operator_id=REFERENCE,operator_schema_sha256=operators[REFERENCE],
            children=[],attributes=dict(source=deepcopy(ref),source_definition_sha256=receipt['source_definition_sha256'],
                                        output_symbol_id=source['definition']['output_symbol_ids'][0])))
    nodes.append(dict(id='sum',operator_id=ADD,operator_schema_sha256=operators[ADD],
                      children=['left','right'],attributes={}))
    catalog.validate_nodes(_json(dict(nodes=nodes)))
    DefinitionGraph(nodes,'sum')
    return dict(definition=dict(kind='expression_ast',nodes=nodes,root_node_id='sum',binders=[],
                                output_symbol_ids=['response']),domains=domains)
