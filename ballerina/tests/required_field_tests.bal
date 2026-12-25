// Copyright (c) 2026 WSO2 LLC. (http://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.

import ballerina/test;

const REQUIRED_FIELD_ERROR = "Required field is not provided";

function getRequiredFieldSchema() returns EdiSchema|error {
    return getSchema({
        name: "RequiredFieldOrder",
        delimiters: {segment: "~", 'field: "*", component: ":", repetition: "^"},
        segments: [
            {
                code: "HDR",
                tag: "header",
                truncatable: false,
                minOccurances: 1,
                fields: [
                    {tag: "code", required: true},
                    {tag: "orderId", required: true, length: {min: 3, max: 10}},
                    {tag: "quantity", required: true, dataType: "int"},
                    {tag: "items", required: true, repeat: true},
                    {tag: "note"}
                ]
            }
        ]
    });
}

function whitespaceRequiredFieldDataProvider() returns string[][] {
    return [
        ["HDR*   *5*A^B*n~", "orderId"],
        ["HDR* *5*A^B*n~", "orderId"],
        ["HDR*\t\t\t*5*A^B*n~", "orderId"],
        ["HDR**5*A^B*n~", "orderId"],
        ["HDR*ORD1*  *A^B*n~", "quantity"],
        ["HDR*ORD1*5*  *n~", "items"]
    ];
}

@test:Config {
    dataProvider: whitespaceRequiredFieldDataProvider
}
function testWhitespaceOnlyRequiredFieldIsRejectedOnRead(string ediText, string fieldTag) returns error? {
    EdiSchema schema = check getRequiredFieldSchema();
    json|Error result = fromEdiString(ediText, schema);
    if result is json {
        test:assertFail(string `Expected an error for '${ediText}' but got ${result.toJsonString()}`);
    }
    test:assertTrue(result.message().startsWith(string `${REQUIRED_FIELD_ERROR}. Field: ${fieldTag}`), result.message());
}

@test:Config
function testWhitespaceOnlyRequiredFieldIsRejectedWithoutPreserveEmptyFields() returns error? {
    EdiSchema schema = check getRequiredFieldSchema();
    schema.preserveEmptyFields = false;
    json|Error result = fromEdiString("HDR*   *5*A^B*n~", schema);
    test:assertTrue(result is Error && result.message().startsWith(REQUIRED_FIELD_ERROR));
}

@test:Config
function testEmptyTrailingRequiredFieldIsRejectedOnRead() returns error? {
    EdiSchema schema = check getSchema({
        name: "TrailingRequiredField",
        delimiters: {segment: "~", 'field: "*", component: ":", repetition: "^"},
        segments: [
            {
                code: "ITM",
                tag: "item",
                truncatable: false,
                minOccurances: 1,
                fields: [{tag: "code"}, {tag: "item", required: true}, {tag: "quantity", required: true, dataType: "int"}]
            }
        ]
    });
    json result = check fromEdiString("ITM*A-250*12~", schema);
    test:assertEquals(result, {item: {code: "ITM", item: "A-250", quantity: 12}});
    json|Error missing = fromEdiString("ITM*A-250*~", schema);
    test:assertTrue(missing is Error && missing.message().startsWith(string `${REQUIRED_FIELD_ERROR}. Field: quantity`));
}

@test:Config
function testWhitespaceOnlyOptionalFieldIsStillAccepted() returns error? {
    EdiSchema schema = check getRequiredFieldSchema();
    json result = check fromEdiString("HDR*ORD1*5*A^B*  ~", schema);
    test:assertEquals(result, {header: {code: "HDR", orderId: "ORD1", quantity: 5, items: ["A", "B"], note: ""}});
}

@test:Config
function testRequiredFieldWithValueIsRead() returns error? {
    EdiSchema schema = check getRequiredFieldSchema();
    json result = check fromEdiString("HDR*ORD1*5*A^B*n~", schema);
    test:assertEquals(result, {header: {code: "HDR", orderId: "ORD1", quantity: 5, items: ["A", "B"], note: "n"}});
    // Surrounding spaces do not make a value "missing".
    result = check fromEdiString("HDR* ORD1 *5*A^B*n~", schema);
    test:assertEquals(check result.header.orderId, "ORD1");
}

function whitespaceRequiredValueDataProvider() returns json[][] {
    return [[" "], ["   "], ["\t"], [""], [()]];
}

@test:Config {
    dataProvider: whitespaceRequiredValueDataProvider
}
function testWhitespaceOnlyRequiredFieldIsRejectedOnWrite(json orderId) returns error? {
    EdiSchema schema = check getRequiredFieldSchema();
    json message = {header: {code: "HDR", orderId: orderId, quantity: 5, items: ["A", "B"], note: "n"}};
    string|Error result = toEdiString(message, schema);
    if result is string {
        test:assertFail(string `Expected an error for orderId '${orderId.toString()}' but got ${result}`);
    }
    test:assertTrue(result.message().includes(string `${REQUIRED_FIELD_ERROR}. Segment: header, Field: orderId`), result.message());
}

@test:Config
function testWhitespaceOnlyOptionalFieldIsStillWritten() returns error? {
    EdiSchema schema = check getRequiredFieldSchema();
    json message = {header: {code: "HDR", orderId: "ORD1", quantity: 5, items: ["A", "B"], note: " "}};
    string result = check toEdiString(message, schema);
    test:assertEquals(result, "HDR*ORD1*5*A^B* ~\n");
}

@test:Config
function testWhitespaceOnlyRequiredFieldIsRejectedInFixedLengthSchema() returns error? {
    EdiSchema schema = check getSchema({
        name: "FixedLengthRecord",
        delimiters: {segment: "\n", 'field: "FL", component: ":", repetition: "^"},
        segments: [
            {
                code: "REC",
                tag: "rec",
                minOccurances: 1,
                fields: [
                    {tag: "code", startIndex: 1, length: 3},
                    {tag: "id", startIndex: 4, length: 5, required: true},
                    {tag: "name", startIndex: 9, length: 4}
                ]
            }
        ]
    });
    json result = check fromEdiString("RECAB123Jane\n", schema);
    test:assertEquals(check result.rec.id, "AB123");
    result = check fromEdiString("RECAB123    \n", schema);
    test:assertEquals(check result.rec.id, "AB123");
    json|Error missing = fromEdiString("REC     Jane\n", schema);
    test:assertTrue(missing is Error && missing.message().startsWith(string `${REQUIRED_FIELD_ERROR}. Field: id`));
}
