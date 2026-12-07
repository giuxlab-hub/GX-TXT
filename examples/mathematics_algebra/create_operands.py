"""Create one dimensionless practice Function for the Mathematics Explorer Algebra tutorial."""

import numpy as np
from gxtxt import gxtxt_api_call, gxtxt_context, gxtxt_parameter_declare

# Both operands represent 2x + 1 using the centered, scaled coordinate (x - 1)/2.
# This version-qualified synthetic declaration retains the Numeric evaluator's
# complete binary64 state, its provenance and the authenticated provider profile.
PROPOSAL = r'''
{
  "state": {
    "blocks": [
      {
        "block_id": "block.0001",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "cG9seW5vbWlhbF9leHBvcnQ=",
            "decoded_byte_count": 17,
            "decoded_offset": 0,
            "decoded_sha256": "18ca49d34da60f5bdcf4c58e86f12d872fcc0ae150fde68ce3eece908a2f7f06",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 17,
        "decoded_sha256": "18ca49d34da60f5bdcf4c58e86f12d872fcc0ae150fde68ce3eece908a2f7f06",
        "dtype": "uint8",
        "logical_order": "row_major",
        "shape": [
          1,
          17
        ]
      },
      {
        "block_id": "block.0002",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "AAAAAAAAAEAAAAAAAADwPw==",
            "decoded_byte_count": 16,
            "decoded_offset": 0,
            "decoded_sha256": "9268b051ba6a96aea257eeb250cd5b236571933b55ff8fde1d3e3370b4cb243b",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 16,
        "decoded_sha256": "9268b051ba6a96aea257eeb250cd5b236571933b55ff8fde1d3e3370b4cb243b",
        "dtype": "binary64",
        "logical_order": "row_major",
        "shape": [
          2,
          1
        ]
      },
      {
        "block_id": "block.0003",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "AAAAAAAAEEAAAAAAAAAIQA==",
            "decoded_byte_count": 16,
            "decoded_offset": 0,
            "decoded_sha256": "3393d543775c396f4858870c00f209afa11a1299a928c957f6cbbc3ff85657c5",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 16,
        "decoded_sha256": "3393d543775c396f4858870c00f209afa11a1299a928c957f6cbbc3ff85657c5",
        "dtype": "binary64",
        "logical_order": "row_major",
        "shape": [
          2,
          1
        ]
      },
      {
        "block_id": "block.0004",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "AAAAAAAA8D8=",
            "decoded_byte_count": 8,
            "decoded_offset": 0,
            "decoded_sha256": "6c3c396ed6b5c36dcae172271f462051b1266b851e92df3deea8ac65478fd712",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 8,
        "decoded_sha256": "6c3c396ed6b5c36dcae172271f462051b1266b851e92df3deea8ac65478fd712",
        "dtype": "binary64",
        "logical_order": "row_major",
        "shape": [
          1,
          1
        ]
      },
      {
        "block_id": "block.0005",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "AAAAAAAAAEA=",
            "decoded_byte_count": 8,
            "decoded_offset": 0,
            "decoded_sha256": "3f710ac088db33363087de2b9a657541fe5447821debaa9fe5cbd538eb1a5f29",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 8,
        "decoded_sha256": "3f710ac088db33363087de2b9a657541fe5447821debaa9fe5cbd538eb1a5f29",
        "dtype": "binary64",
        "logical_order": "row_major",
        "shape": [
          1,
          1
        ]
      },
      {
        "block_id": "block.0006",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "AAAAAAAA8D8=",
            "decoded_byte_count": 8,
            "decoded_offset": 0,
            "decoded_sha256": "6c3c396ed6b5c36dcae172271f462051b1266b851e92df3deea8ac65478fd712",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 8,
        "decoded_sha256": "6c3c396ed6b5c36dcae172271f462051b1266b851e92df3deea8ac65478fd712",
        "dtype": "binary64",
        "logical_order": "row_major",
        "shape": [
          1,
          1
        ]
      },
      {
        "block_id": "block.0007",
        "byte_order": "little_endian",
        "chunks": [
          {
            "data_base64": "Y2VudGVyX3NjYWxl",
            "decoded_byte_count": 12,
            "decoded_offset": 0,
            "decoded_sha256": "4df84e5e1c5a479ad2bc8137a2832a42ceadb445ac34e8cdd769c58d8ace0aca",
            "index": 0
          }
        ],
        "component_order": "real_then_imaginary_per_element",
        "decoded_byte_count": 12,
        "decoded_sha256": "4df84e5e1c5a479ad2bc8137a2832a42ceadb445ac34e8cdd769c58d8ace0aca",
        "dtype": "uint8",
        "logical_order": "row_major",
        "shape": [
          1,
          12
        ]
      }
    ],
    "construction_status": "synthetic_declared_unaccepted",
    "dependencies": [
      {
        "dependency_id": "numeric.owner",
        "role": "numeric_owner",
        "source": {
          "content_sha256": "5c3b48fad54e5d186b96f708396eb863ea1f9784d2f4cad9edc58742f1ce32cb",
          "id": "NUMERIC_API_v1",
          "kind": "provider_model",
          "revision": "installed.backend.v1"
        }
      }
    ],
    "owner": {
      "api_id": "NUMERIC_API_v1",
      "evaluate_operation_id": "polynomial_evaluate",
      "implementation_source": {
        "content_sha256": "5c3b48fad54e5d186b96f708396eb863ea1f9784d2f4cad9edc58742f1ce32cb",
        "id": "NUMERIC_API_v1",
        "kind": "provider_model",
        "revision": "installed.backend.v1"
      },
      "restore": {
        "kind": "direct_state_original_evaluator"
      }
    },
    "schema": "gxtxt.complete_retained_state.proposal.v1",
    "state": {
      "fields": [
        {
          "name": "kind",
          "value": {
            "block_id": "block.0001",
            "kind": "character_array"
          }
        },
        {
          "name": "coefficients",
          "value": {
            "block_id": "block.0002",
            "kind": "numeric_array"
          }
        },
        {
          "name": "scaled_coefficients",
          "value": {
            "block_id": "block.0003",
            "kind": "numeric_array"
          }
        },
        {
          "name": "x_center",
          "value": {
            "block_id": "block.0004",
            "kind": "numeric_array"
          }
        },
        {
          "name": "x_scale",
          "value": {
            "block_id": "block.0005",
            "kind": "numeric_array"
          }
        },
        {
          "name": "degree",
          "value": {
            "block_id": "block.0006",
            "kind": "numeric_array"
          }
        },
        {
          "name": "scaling",
          "value": {
            "block_id": "block.0007",
            "kind": "character_array"
          }
        }
      ],
      "kind": "scalar_struct"
    },
    "state_profile": {
      "id": "gxtxt.numeric.scaled-polynomial.binary64.v1",
      "profile_sha256": "23c7c22462ddff19ec90470cba58811ecc17c462ec0a0c0c396080de04c6da9d",
      "version": "1.0.0"
    },
    "state_projection_sha256": "11bca794604144e4f1fece974226be29fc5b43cd50095ed94459b374ffe42295",
    "total_decoded_byte_count": 85
  }
}
'''

gxtxt_parameter_declare('operand', 'string', default='A',
                        description='Practice operand to publish (A or B)')
letter = gxtxt_context()['parameters']['operand'].strip().upper()
if letter not in ('A', 'B'):
    raise ValueError('Choose operand A or B.')

api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
provider = 'polynomial.scaled_binary64_v1'
arguments = np.frombuffer(PROPOSAL.encode('utf-8'), dtype=np.uint8).copy()
bounds = {'lower': {'kind': 'integer', 'decimal': '-1'},
          'upper': {'kind': 'integer', 'decimal': '2'}}
result = gxtxt_api_call(api, 'construct_function',
                        [provider, arguments, bounds, 'Retained polynomial operand ' + letter])
target = {'dataset_id': 'algebra.operand.' + letter.lower(),
          'label': 'Algebra operand ' + letter}
published = gxtxt_api_call(api, 'publish_function',
                           [provider, result['function_uint8'], target])
print('Published', published['dataset_id'], published['sha256'])
