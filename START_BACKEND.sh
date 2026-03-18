#!/bin/bash
echo "Starting LeafScan Backend..."
cd backend
python3.13 -m pip install -r requirements.txt
python3.13 -m uvicorn backend:app --reload --port 8000

